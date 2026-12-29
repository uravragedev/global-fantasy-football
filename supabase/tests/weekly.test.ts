import { afterEach, beforeEach, describe, expect, it } from 'vitest';
import { ClientDatabase, type Database } from '../../worker/src/database.ts';
import {
  closeGameweek,
  finaliseGameweek,
  refreshStandings,
  runDue,
  type NewPrice,
} from '../../worker/src/weekly/weeklyJobs.ts';
import { at, Harness } from './harness.ts';

let h: Harness;
let db: ClientDatabase;

beforeEach(async () => {
  h = await Harness.open();
  await h.seedFootball();
  db = new ClientDatabase(h.client);
});
afterEach(() => h.close());

const HOUR = 3_600_000;
/** `hours` after gameweek `week` closes. One more millisecond, because Postgres stores finer times. */
const after = async (week: number, hours: number) =>
  new Date(
    (await h.value<Date>('select closes_at from gameweeks where id = $1', week)).getTime() +
      hours * HOUR +
      1,
  );
async function squad(offset = 0): Promise<number> {
  await h.actAs(await h.createUser());
  const team = h.team(offset);
  const id = await h.value(
    'select create_squad($1, $2, $3, $4)',
    'Test',
    team,
    at(team, 9),
    at(team, 5),
  );
  // Jobs have no signed-in user.
  await h.rows(
    `select set_config('request.jwt.claim.sub', '', true), set_config('request.jwt.claims', '', true)`,
  );
  return id;
}
async function fixture(options: {
  id?: number;
  home: number;
  away: number;
  week?: number;
  status?: string;
  kickoff?: string;
  leagueSeason?: number;
}): Promise<number> {
  return h.value(
    `insert into fixtures (provider_id, league_season_id, gameweek_id, home_club_id, away_club_id, kickoff_at, status)
     values ($1, $2, $3, $4, $5, $6, $7) returning id`,
    options.id ?? Math.floor(Math.random() * 1e9),
    options.leagueSeason ?? 1,
    options.week ?? 1,
    options.home,
    options.away,
    options.kickoff ?? new Date().toISOString(),
    options.status ?? 'finished',
  );
}
/** Club 1's striker and midfielder score, so that points, coins and awards are not all equal. */
async function playFirstWeek(status = 'finished') {
  const match = await fixture({ home: 1, away: 2, status });
  for (const [player, points] of [
    [h.player(10, 'FWD'), 9],
    [h.player(5, 'DEF'), 4],
  ]) {
    await h.rows(
      `insert into player_fixture_stats (player_id, fixture_id, club_id, minutes, source_hash) values ($1, $2, 1, 90, 'h')`,
      player,
      match,
    );
    await h.rows(
      `insert into player_fixture_points values ($1, $2, 1, $3, $3, '[]', 1, 1)`,
      player,
      match,
      points,
    );
  }
  return match;
}
/** Everything the weekly jobs write, without times. */
async function state() {
  const tables: Record<string, string> = {
    gameweeks: 'select id, status from gameweeks order by id',
    squads:
      'select id, free_transfers, relief_transfers, coins, total_points, version from squads order by id',
    weeks:
      'select squad_id, gameweek_id, captain_id, points, counts_for from squad_gameweeks order by 1, 2',
    lineups:
      'select squad_id, gameweek_id, player_id, slot, multiplier from lineup_players order by 1, 2, 3',
    prices:
      'select player_id, gameweek_id, price, delta, ownership_pct from player_prices order by 1, 2',
    players: 'select id, current_price, ownership_pct from players order by id',
    leagues: 'select id, activity, resumes_on from leagues order by id',
    coins: 'select squad_id, gameweek_id, reason, amount from coin_transactions order by 1, 2, 3',
    leaderboard:
      'select scope, scope_key, squad_id, rank, prev_rank, points from leaderboard_entries order by 1, 2, 3',
    h2h: 'select id, home_points, away_points from h2h_matches order by id',
    awards: 'select gameweek_id, award, squad_id, value from league_awards order by 1, 2, 3',
    themes: 'select start_gameweek, name, status from fantasy_leagues order by id',
    packs:
      'select gameweek_id, pack_type_id, player_id, rarity from pack_pool_players order by 1, 2, 3',
  };
  const result: Record<string, unknown> = {};
  for (const [name, sql] of Object.entries(tables)) result[name] = await h.rows(sql);
  return result;
}
const statuses = async () =>
  (await h.rows<{ status: string }>('select status from gameweeks order by id limit 3')).map(
    (row) => row.status,
  );

describe('the weekly close', () => {
  it('opens the next gameweek with free transfers, prices and ownership', async () => {
    const [first] = [await squad(), await squad(1), await squad(2)];
    await h.rows(`update profiles set created_at = now() - interval '8 days'`);
    await h.rows(
      `insert into squad_changes (squad_id, gameweek_id, kind) select id, 1, 'lineup' from squads where id <> $1`,
      first,
    );
    await closeGameweek(db, 1);
    expect(await statuses()).toEqual(['provisional', 'open', 'upcoming']);
    expect(await h.rows('select distinct free_transfers from squads')).toEqual([
      { free_transfers: 2 },
    ]);
    expect(await h.value('select count(*) from player_prices where gameweek_id = 2')).toBe(300);
    // Squads 2 and 3 count. The first one did nothing all week.
    const owned = (player: number) =>
      h.value('select ownership_pct from players where id = $1', player);
    expect(await owned(at(h.team(1), 0))).toBe(50);
    expect(await owned(at(h.team(0), 0))).toBe(0);
  });

  it('uses good prices, and keeps the old ones when the check fails', async () => {
    const [a, b] = [h.player(1, 'FWD'), h.player(2, 'FWD')];
    const price = (player_id: number, value: number): NewPrice => ({
      player_id,
      price: value,
      fair_value: value,
      net_transfers_pct: 0,
      components: {},
    });
    const calm = [3, 4, 5, 6].map((club) => price(h.player(club, 'FWD'), 6));
    const alerts: string[] = [];
    const close = (week: number, prices: () => Promise<NewPrice[]>) =>
      closeGameweek(db, week, { prices, alert: (message) => alerts.push(message) });
    const current = (player: number) =>
      h.value('select current_price from players where id = $1', player);

    await close(1, () => Promise.resolve([price(a, 6.3), ...calm]));
    expect(await current(a)).toBe(6.3);
    expect(alerts).toEqual([]);

    const bad: (() => Promise<NewPrice[]>)[] = [
      () => Promise.resolve([price(a, 6.7), ...calm]), // too big a step
      () => Promise.resolve([price(a, 6.4), price(b, 6.1), ...calm.slice(0, 2)]), // too many moves
      () => Promise.reject(new Error('no data')),
    ];
    for (const [i, prices] of bad.entries()) {
      await close(i + 2, prices);
      expect(await current(a)).toBe(6.3);
      expect(await statuses()).toBeTruthy();
      expect(await h.value('select status from gameweeks where id = $1', i + 3)).toBe('open');
    }
    expect(alerts.map((message) => message.split(': ')[1])).toEqual([
      'PRICE_CHECK',
      'PRICE_CHECK',
      'no data',
    ]);
  });

  it('notices quiet leagues and gives relief transfers once', async () => {
    const id = await squad(); // 10 players in league 1, 5 in league 2
    const soon = (days: number) => new Date(Date.now() + days * 24 * HOUR).toISOString();
    await h.rows(`insert into league_seasons (provider_id, league_id, season_id, label, starts_on, ends_on)
      values (2, 2, 1, 'x', current_date - 100, current_date + 100)`);
    await fixture({ home: 1, away: 2, week: 2, status: 'scheduled', kickoff: soon(5) });
    const resumes = await fixture({
      home: 11,
      away: 12,
      week: 5,
      status: 'scheduled',
      kickoff: soon(30),
      leagueSeason: 2,
    });
    const leagues = () => h.rows('select id, activity from leagues order by id');
    const relief = () => h.value('select relief_transfers from squads where id = $1', id);
    await closeGameweek(db, 1);
    expect(await leagues()).toEqual([
      { id: 1, activity: 'active' },
      { id: 2, activity: 'break' },
    ]);
    expect(await relief()).toBe(3);
    expect(await h.value('select resumes_on is not null from leagues where id = 2')).toBe(true);
    await h.rows('update squads set relief_transfers = 0');
    await closeGameweek(db, 2);
    expect(await relief()).toBe(0); // still the same break
    await h.rows(
      `update fixtures set kickoff_at = now() + interval '20 days' where id = $1`,
      resumes,
    );
    await closeGameweek(db, 3);
    expect(await h.value('select activity from leagues where id = 2')).toBe('active');
    // The season is over and no other one is known.
    await h.rows('delete from fixtures where id = $1', resumes);
    await fixture({ home: 11, away: 12, week: 1, kickoff: soon(-40), leagueSeason: 2 });
    await h.rows('update league_seasons set ends_on = current_date - 1 where league_id = 2');
    await closeGameweek(db, 4);
    expect(await h.value('select activity from leagues where id = 2')).toBe('ended');
  });

  it('leaves leagues alone when no match is known yet', async () => {
    await closeGameweek(db, 1);
    expect(await h.rows('select distinct activity from leagues')).toEqual([{ activity: 'active' }]);
  });

  it('ends quietly with the last gameweek', async () => {
    await h.rows('delete from gameweeks where number > 1');
    await closeGameweek(db, 1);
    expect(await statuses()).toEqual(['provisional']);
    await finaliseGameweek(db, 1);
    expect(await statuses()).toEqual(['final']);
  });
});

describe('finalising', () => {
  it('scores in batches and gives coins once', async () => {
    for (let i = 0; i < 5; i++) await squad(i);
    await playFirstWeek();
    await closeGameweek(db, 1);
    const lines: string[] = [];
    await finaliseGameweek(db, 1, { batchSize: 2, log: (line) => lines.push(line) });
    expect(lines).toEqual([
      'Gameweek 1: 2 squads are scored.',
      'Gameweek 1: 4 squads are scored.',
      'Gameweek 1: 5 squads are scored.',
      'Gameweek 1 is final.',
    ]);
    // Captain 9 x 2, defender 4.
    expect(await h.value('select max(points) from squad_gameweeks where gameweek_id = 1')).toBe(22);
    const before = await state();
    await finaliseGameweek(db, 1, { batchSize: 2 });
    expect(await state()).toEqual(before);
    expect(await h.value(`select count(*) from coin_transactions where reason = 'gameweek'`)).toBe(
      5,
    );
  });
});

/** Fails the `n`th time a step is about to finish, as if the process had been killed. */
class Fragile implements Database {
  private steps = 0;
  constructor(
    private readonly inner: Database,
    private readonly stopAt: number,
    private readonly counter: { n: number } = { n: 0 },
  ) {}

  async query<T extends object>(sql: string, params?: unknown[]): Promise<T[]> {
    if (sql.includes(`set status = 'succeeded'`) && ++this.counter.n === this.stopAt)
      throw new Error('killed');
    return this.inner.query<T>(sql, params);
  }

  transaction<T>(work: (tx: Database) => Promise<T>): Promise<T> {
    return this.inner.transaction((tx) => work(new Fragile(tx, this.stopAt, this.counter)));
  }
}

describe('a run that is killed', () => {
  it('ends the same as a clean run, whichever step it stopped at', async () => {
    const squads = [await squad(), await squad(1), await squad(2)];
    await playFirstWeek();
    const now = await after(1, 25);
    await h.rows('savepoint start');

    const clean = { n: 0 };
    await runDue(new Fragile(db, 0, clean), now, { batchSize: 2 });
    const expected = await state();
    expect(clean.n).toBeGreaterThan(15);

    for (let stopAt = 1; stopAt <= clean.n; stopAt++) {
      await h.rows('rollback to savepoint start');
      await expect(runDue(new Fragile(db, stopAt), now, { batchSize: 2 })).rejects.toThrow(
        'killed',
      );
      await runDue(db, now, { batchSize: 2 });
      expect(await state(), `stopped at step ${stopAt}`).toEqual(expected);
    }
    expect(squads).toHaveLength(3);
  });
});

describe('what is due', () => {
  it('follows the clock', async () => {
    await squad();
    expect(await runDue(db, await after(1, -1))).toEqual([]);
    expect(await runDue(db, await after(1, 0))).toEqual(['close 1']);
    expect(await runDue(db, await after(1, 23.9))).toEqual([]);
    expect(await runDue(db, await after(1, 24))).toEqual(['finalise 1']);
    expect(await runDue(db, await after(1, 24))).toEqual([]);
  });

  it('catches up in the right order after days without a worker', async () => {
    await squad();
    expect(await runDue(db, await after(2, 30))).toEqual([
      'close 1',
      'finalise 1',
      'close 2',
      'finalise 2',
    ]);
    expect(await statuses()).toEqual(['final', 'final', 'open']);
  });

  it('closes on time with a live match, and finalises after it', async () => {
    await squad();
    const match = await playFirstWeek('live');
    const alerts: string[] = [];
    const run = async (hours: number) =>
      runDue(db, await after(1, hours), { alert: (message) => alerts.push(message) });
    expect(await run(0)).toEqual(['close 1']);
    expect(await run(24)).toEqual([]);
    expect(alerts).toEqual(['Gameweek 1 waits for a match that is still live.']);
    await h.rows(`update fixtures set status = 'finished' where id = $1`, match);
    expect(await run(25)).toEqual(['finalise 1']);
  });

  it('does not wait for a stuck feed for ever', async () => {
    await playFirstWeek('live');
    await runDue(db, await after(1, 0));
    expect(await runDue(db, await after(1, 47))).toEqual([]);
    expect(await runDue(db, await after(1, 48))).toEqual(['finalise 1']);
  });

  it('opens a country break when the week before it is final', async () => {
    await h.rows(
      `update app_config set value = value || '{"country_min_squads": 1}' where key = 'social'`,
    );
    await h.actAs(await h.createUser('US'));
    const team = h.team();
    await h.value('select create_squad($1, $2, $3, $4)', 'United', team, at(team, 9), at(team, 5));
    await squad();
    await h.rows(`insert into international_breaks (season_id, starts_on, ends_on, matches)
      select 1, (closes_at at time zone 'UTC')::date, (closes_at at time zone 'UTC')::date + 8, 2 from gameweeks where id = 2`);
    await runDue(db, await after(1, 24));
    expect(await h.value('select count(*) from country_matches')).toBe(0);
    await runDue(db, await after(2, 24));
    expect(await h.value('select count(*) from country_matches')).toBe(2);
  });
});

describe('daily standings', () => {
  it('count without auto-subs and leave final weeks alone', async () => {
    const id = await squad();
    await playFirstWeek();
    await h.rows('select refresh_player_gameweek_points(1)');
    expect(await refreshStandings(db)).toBe(1);
    expect(await h.value('select total_points from squads where id = $1', id)).toBe(22);
    await closeGameweek(db, 1);
    await finaliseGameweek(db, 1);
    await h.rows('update player_gameweek_points set points = 99');
    await refreshStandings(db);
    expect(await h.value('select total_points from squads where id = $1', id)).toBe(22);
  });
});
