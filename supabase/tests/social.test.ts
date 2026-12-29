import { randomUUID } from 'node:crypto';
import pg from 'pg';
import { afterEach, beforeEach, describe, expect, it } from 'vitest';
import { at, DATABASE_URL, Harness, swapped } from './harness.ts';

const LINEUP = 'select save_lineup($1, $2, $3, $4, $5)';

let h: Harness;
let ada: string;

beforeEach(async () => {
  h = await Harness.open();
  await h.seedFootball();
  ada = await h.createUser();
  await h.actAs(ada);
});
afterEach(() => h.close());

const createSquad = (team = h.team()) =>
  h.value('select create_squad($1, $2, $3, $4)', 'Test squad', team, at(team, 9), at(team, 5));
/** A new user with a squad. Leaves the harness acting as that user. */
async function newManager(options: { country?: string; team?: number[] } = {}) {
  const user = await h.createUser(options.country);
  await h.actAs(user);
  return { user, squad: await createSquad(options.team) };
}
const version = (squad: number) => h.value('select version from squads where id = $1', squad);
const roll = (from: number) => h.value('select roll_gameweek($1, $2)', from, from + 1);
const finalise = (gameweek: number) =>
  h.rows(`update gameweeks set status = 'final' where id = $1`, gameweek);
const givePoints = (player: number, gameweek: number, points: number) =>
  h.rows(
    `insert into player_gameweek_points values ($1, $2, $3, 90, 1)
     on conflict (gameweek_id, player_id) do update set points = excluded.points`,
    player,
    gameweek,
    points,
  );
const score = (squad: number, gameweek: number) =>
  h.value('select score_squad_gameweek($1, $2, true)', squad, gameweek);
const setOwnership = (player: number, gameweek: number, percent: number) =>
  h.rows(
    `insert into player_prices (player_id, gameweek_id, price, delta, fair_value, ownership_pct, components)
     values ($1, $2, 6, 0, 6, $3, '{}')`,
    player,
    gameweek,
    percent,
  );
const setScore = (squad: number, gameweek: number, points: number) =>
  h.rows(
    'update squad_gameweeks set points = $3, scored_at = now() where squad_id = $1 and gameweek_id = $2',
    squad,
    gameweek,
    points,
  );

/** Ada's league with these other members, started. Its first matches are in gameweek 2. */
async function league(owner: string, others: string[], name = 'Mates'): Promise<number> {
  await h.actAs(owner);
  const [row] = await h.rows<{ fantasy_league_id: string; invite_code: string }>(
    'select * from create_private_league($1, 20)',
    name,
  );
  if (row === undefined) throw new Error('no league');
  for (const user of others) {
    await h.actAs(user);
    await h.value('select join_league($1)', row.invite_code);
  }
  await h.actAs(owner);
  await h.value('select start_private_league($1)', row.fantasy_league_id);
  return Number(row.fantasy_league_id);
}

describe('league awards', () => {
  const awards = (gameweek = 2) =>
    h.rows<{ award: string; squad_id: number; player_id: number | null; value: number }>(
      `select award, squad_id::int, player_id::int, value::float from league_awards
       where gameweek_id = $1 order by award, squad_id`,
      gameweek,
    );
  const give = (gameweek = 2) => h.value('select award_league_titles($1)', gameweek);

  it('go to the best captain, worst bench and best find, and stay right after a rerun', async () => {
    const [mine, theirs] = [h.team(), h.team(3)];
    const squad = await createSquad(mine);
    const bob = await newManager({ team: theirs });
    await league(ada, [bob.user]);
    await roll(1);
    await givePoints(at(mine, 9), 2, 8); // my captain
    await givePoints(at(theirs, 9), 2, 5);
    await givePoints(at(mine, 13), 2, 3); // my bench
    await givePoints(at(theirs, 14), 2, 7);
    // Everyone who starts plays, so nobody comes on.
    for (const id of [...mine.slice(0, 11), ...theirs.slice(0, 11)])
      await h.rows(
        `insert into player_gameweek_points values ($1, 2, 0, 90, 1) on conflict do nothing`,
        id,
      );
    await setOwnership(at(mine, 9), 2, 40);
    await setOwnership(at(theirs, 9), 2, 4.9);
    for (const id of [squad, bob.squad]) await score(id, 2);
    await h.expectError('GAMEWEEK_STATE', 'select award_league_titles(2)');
    await finalise(2);

    const expected = [
      { award: 'best_captain', squad_id: squad, player_id: at(mine, 9), value: 16 },
      { award: 'best_find', squad_id: bob.squad, player_id: at(theirs, 9), value: 5 },
      { award: 'worst_bench', squad_id: bob.squad, player_id: null, value: 7 },
    ];
    expect(await give()).toBe(3);
    expect(await awards()).toEqual(expected);
    await give();
    expect(await awards()).toEqual(expected);

    await givePoints(at(theirs, 9), 2, 10); // a correction
    await score(bob.squad, 2);
    await give();
    expect((await awards())[0]).toMatchObject({ squad_id: bob.squad, value: 20 });
  });

  it('are shared when equal, and not given for nothing', async () => {
    const squad = await createSquad();
    const bob = await newManager();
    await league(ada, [bob.user]);
    await roll(1);
    await givePoints(at(h.team(), 9), 2, 6);
    for (const id of [squad, bob.squad]) await score(id, 2);
    await finalise(2);
    await give();
    expect(await awards()).toEqual([
      { award: 'best_captain', squad_id: squad, player_id: at(h.team(), 9), value: 12 },
      { award: 'best_captain', squad_id: bob.squad, player_id: at(h.team(), 9), value: 12 },
    ]);
  });

  it('count the vice-captain when he takes over, and leave out Bench Boost', async () => {
    const team = h.team();
    const squad = await createSquad(team);
    const bob = await newManager({ team: h.team(3) });
    await league(ada, [bob.user]);
    await roll(1);
    await h.rows(
      `update squad_gameweeks set chip = 'bench_boost' where squad_id = $1 and gameweek_id = 2`,
      squad,
    );
    await givePoints(at(team, 5), 2, 4); // the captain does not play
    await givePoints(at(team, 14), 2, 9);
    for (const id of [squad, bob.squad]) await score(id, 2);
    await finalise(2);
    await give();
    expect(await awards()).toEqual([
      { award: 'best_captain', squad_id: squad, player_id: at(team, 5), value: 8 },
    ]);
  });

  it('are hidden from outsiders', async () => {
    const squad = await createSquad();
    const [bob, outsider] = [await newManager(), await newManager()];
    await league(ada, [bob.user]);
    await roll(1);
    await givePoints(at(h.team(), 9), 2, 6);
    for (const id of [squad, bob.squad]) await score(id, 2);
    await finalise(2);
    await give();
    const visible = async (user: string) => {
      await h.actAs(user);
      await h.rows('set local role authenticated');
      const n = await h.value('select count(*) from league_awards');
      await h.expectError('permission denied', 'delete from league_awards');
      await h.expectError('permission denied', 'select award_league_titles(2)');
      await h.rows('reset role');
      return n;
    };
    expect(await visible(bob.user)).toBe(2);
    expect(await visible(outsider.user)).toBe(0);
  });
});

describe('rivalry', () => {
  const rivalry = (opponent: string) =>
    h.rows(
      `select season_id season, gameweek_number week, my_points::float mine, opponent_points::float theirs
       from get_rivalry($1)`,
      opponent,
    );

  it('counts a gameweek once, from both sides, and only when it is final', async () => {
    const squad = await createSquad();
    const bob = await newManager();
    await league(ada, [bob.user]);
    await league(bob.user, [ada], 'Second');
    for (const [week, mine, theirs] of [
      [2, 50, 40.5],
      [3, 30, 60],
      [4, 1, 2],
    ] as const) {
      await roll(week - 1);
      await setScore(squad, week, mine);
      await setScore(bob.squad, week, theirs);
      await h.rows('select resolve_h2h($1)', week);
      if (week < 4) await finalise(week);
    }
    expect(await h.value('select count(*) from h2h_matches where gameweek_id = 2')).toBe(2);
    await h.actAs(ada);
    expect(await rivalry(bob.user)).toEqual([
      { season: 1, week: 3, mine: 30, theirs: 60 },
      { season: 1, week: 2, mine: 50, theirs: 40.5 },
    ]);
    await h.actAs(bob.user);
    expect(await rivalry(ada)).toEqual([
      { season: 1, week: 3, mine: 60, theirs: 30 },
      { season: 1, week: 2, mine: 40.5, theirs: 50 },
    ]);
    // Someone who never played them learns nothing.
    await newManager();
    expect(await rivalry(ada)).toEqual([]);
    // The record goes with the account.
    await h.actAs(ada);
    await h.rows('delete from auth.users where id = $1', bob.user);
    expect(await rivalry(bob.user)).toEqual([]);
  });

  it('leaves out weeks against the league average', async () => {
    const squad = await createSquad();
    const [bob, cy] = [await newManager(), await newManager()];
    await league(ada, [bob.user, cy.user]);
    for (const week of [2, 3, 4]) {
      await roll(week - 1);
      for (const id of [squad, bob.squad, cy.squad]) await setScore(id, week, 10);
      await h.rows('select resolve_h2h($1)', week);
      await finalise(week);
    }
    await h.actAs(ada);
    // Three weeks, one of them against the average.
    expect((await rivalry(bob.user)).length + (await rivalry(cy.user)).length).toBe(2);
  });

  it('adds up seasons', async () => {
    const squad = await createSquad();
    const bob = await newManager();
    const id = await league(ada, [bob.user]);
    await roll(1);
    await h.rows('select resolve_h2h(2)');
    await finalise(2);
    await h.rows(`insert into seasons (name, status, starts_at, long_stop_at)
      values ('Next', 'upcoming', now() + interval '1 year', now() + interval '2 years')`);
    const next =
      await h.value(`insert into gameweeks (season_id, number, opens_at, closes_at, status)
      values (2, 1, now() + interval '1 year', now() + interval '53 weeks', 'final') returning id`);
    const squads: number[] = [];
    for (const user of [ada, bob.user])
      squads.push(
        await h.value(
          `insert into squads (user_id, season_id, name, bank, joined_gameweek_id) values ($1, 2, 'New', 0, $2) returning id`,
          user,
          next,
        ),
      );
    await h.rows(
      `insert into h2h_matches (fantasy_league_id, gameweek_id, home_squad_id, away_squad_id, home_points, away_points, resolved_at)
       values ($1, $2, $3, $4, 7, 9, now())`,
      id,
      next,
      ...[at(squads, 1), at(squads, 0)],
    );
    await h.actAs(ada);
    expect(await rivalry(bob.user)).toMatchObject([
      { season: 2, week: 1, mine: 9, theirs: 7 },
      { season: 1, week: 2 },
    ]);
    expect(squad).toBeGreaterThan(0);
  });
});

describe('theme weeks', () => {
  const join = (id: number) => h.value('select join_league(p_fantasy_league_id => $1)', id);
  const points = async (id: number) => {
    await h.rows('select refresh_league_points($1)', id);
    return h.value('select points from fantasy_league_members where fantasy_league_id = $1', id);
  };
  /** A theme in the open gameweek 1. */
  const theme = (rule: object) =>
    h.value(
      `insert into fantasy_leagues (season_id, kind, name, start_gameweek, end_gameweek, rule)
       values (1, 'event', 'Theme', 1, 1, $1) returning id`,
      JSON.stringify(rule),
    );

  it('come every fourth gameweek, two weeks ahead, once', async () => {
    expect(await h.value('select create_theme_weeks()')).toBe(0);
    await roll(1);
    expect(await h.value('select create_theme_weeks()')).toBe(1);
    expect(await h.value('select create_theme_weeks()')).toBe(0);
    for (const week of [2, 3, 4, 5]) await roll(week);
    await h.value('select create_theme_weeks()');
    expect(
      await h.rows(
        `select start_gameweek week, name, rule->>'theme' theme from fantasy_leagues order by 1`,
      ),
    ).toEqual([
      { week: 4, name: 'Under-21s only', theme: 'under_21' },
      { week: 8, name: 'Beyond the big five', theme: 'beyond_big_five' },
    ]);
  });

  it.each([
    [0, 0],
    [3, 1 + 2 + 3],
    [5, 1 + 2 + 3 + 4 + 5],
    [6, 2 + 3 + 4 + 5 + 6],
  ])(
    'count the best five of %i matching starters, without the armband',
    async (matching, total) => {
      const team = h.team();
      const squad = await createSquad(team);
      const id = await theme({ under_age: 21, best_of: 5 });
      await join(id);
      // From the captain down, so that he matches first.
      for (let i = 0; i < 11; i++) {
        const player = at(team, 10 - i);
        await givePoints(player, 1, i + 1);
        await h.rows(
          'update players set birth_date = $2 where id = $1',
          player,
          i < matching ? '2012-01-01' : '1990-01-01',
        );
      }
      await givePoints(at(team, 13), 1, 50); // a young player on the bench
      await h.rows(`update players set birth_date = '2012-01-01' where id = $1`, at(team, 13));
      await score(squad, 1);
      expect(await points(id)).toBe(total);
    },
  );

  it('take age on the day the gameweek opens, and never guess it', async () => {
    const id = at(h.team(), 1);
    const fits = () => h.value<boolean>(`select matches_rule('{"under_age": 21}', $1, 1)`, id);
    expect(await fits()).toBe(false); // no birth date
    const born = (days: number) =>
      h.rows(
        `update players set birth_date = (select (opens_at at time zone 'UTC')::date - interval '21 years'
           + make_interval(days => $2) from gameweeks where id = 1) where id = $1`,
        id,
        days,
      );
    await born(1); // turns 21 during the gameweek
    expect(await fits()).toBe(true);
    await born(0); // turns 21 on the day it opens
    expect(await fits()).toBe(false);
  });

  it('know leagues, ownership and continents', async () => {
    const team = h.team(); // clubs 1-10 are in AAA1 (UEFA), 11-15 in EEE1 (CAF)
    const squad = await createSquad(team);
    for (let i = 0; i < 11; i++) await givePoints(at(team, i), 1, 1);
    await givePoints(at(team, 0), 1, 7);
    await givePoints(at(team, 10), 1, 4);
    await score(squad, 1);
    const total = async (rule: object) => {
      await h.rows(`delete from fantasy_leagues where kind = 'event'`);
      const id = await theme({ ...rule, best_of: 5 });
      await join(id);
      return points(id);
    };
    expect(await total({ exclude_leagues: ['AAA1'] })).toBe(4);
    expect(await total({ one_per_confederation: true })).toBe(11);
    await setOwnership(at(team, 0), 1, 4.99);
    await setOwnership(at(team, 10), 1, 5);
    expect(await total({ max_ownership: 5 })).toBe(7);
  });

  it('close when the first player of the squad locks', async () => {
    const squad = await createSquad();
    const id = await theme({ under_age: 21, best_of: 5 });
    await h.rows(
      `insert into fixtures (provider_id, league_season_id, gameweek_id, home_club_id, away_club_id, kickoff_at, status)
       values (1, 1, 1, 1, 2, now() - interval '1 minute', 'live')`,
    );
    await h.expectError('THEME_CLOSED', 'select join_league(p_fantasy_league_id => $1)', id);
    // Clubs 1 and 2 are not in this squad.
    await newManager({ team: h.team(2).map((p, i) => (i < 14 ? p : h.player(17, 'FWD', 1))) });
    await join(id);
    expect(squad).toBeGreaterThan(0);
  });

  it('give the top 5% a badge once, with ties, and to nobody without points', async () => {
    const team = h.team();
    const other = h.team(3);
    const squads = [await createSquad(team)];
    const users = [ada];
    const id = await theme({ best_of: 5 });
    await join(id);
    for (const t of [team, other]) {
      const m = await newManager({ team: t });
      await join(id);
      squads.push(m.squad);
      users.push(m.user);
    }
    await givePoints(at(team, 9), 1, 5);
    for (const squad of squads) await score(squad, 1);
    await finalise(1);
    expect(await h.value('select finish_theme_week(1)')).toBe(2);
    expect(await h.value('select finish_theme_week(1)')).toBe(0);
    expect(await h.rows('select user_id from user_cosmetics order by user_id')).toEqual(
      [ada, at(users, 1)].sort().map((user_id) => ({ user_id })),
    );
    await h.expectError('LEAGUE_STARTED', 'select join_league(p_fantasy_league_id => $1)', id);
  });

  it('show which players fit', async () => {
    const team = h.team();
    await createSquad(team);
    const id = await theme({ exclude_leagues: ['AAA1'], best_of: 5 });
    await h.rows('set local role authenticated');
    const fitting = await h.rows<{ id: string; is_starter: boolean }>(
      'select player_id id, is_starter from get_theme_matches($1)',
      id,
    );
    await h.rows('reset role');
    expect(fitting.filter((r) => r.is_starter)).toHaveLength(1);
    expect(fitting.map((r) => Number(r.id)).sort((a, b) => a - b)).toEqual(
      team.slice(10).sort((a, b) => a - b),
    );
  });
});

describe('global leagues', () => {
  it('ignore a player who was not eligible, like the squad total', async () => {
    const team = h.team();
    const squad = await createSquad(team);
    const id =
      await h.value(`insert into fantasy_leagues (season_id, kind, name, start_gameweek, rule)
      values (1, 'global', 'Africa', 1, '{"confederations": ["CAF"]}') returning id`);
    await h.value('select join_league(p_fantasy_league_id => $1)', id);
    await givePoints(at(team, 10), 1, 9);
    await h.rows(
      'update lineup_players set is_eligible = false where player_id = $1',
      at(team, 10),
    );
    expect(await score(squad, 1)).toBe(0);
    await h.rows('select refresh_league_points($1)', id);
    expect(await h.value('select points from fantasy_league_members')).toBe(0);
  });

  it('still double the captain', async () => {
    const team = h.team();
    const squad = await createSquad(team);
    const id =
      await h.value(`insert into fantasy_leagues (season_id, kind, name, start_gameweek, rule)
      values (1, 'global', 'Europe', 1, '{"confederations": ["UEFA"], "tiers": ["A"]}') returning id`);
    await h.value('select join_league(p_fantasy_league_id => $1)', id);
    await givePoints(at(team, 9), 1, 9);
    await score(squad, 1);
    await h.rows('select refresh_league_points($1)', id);
    expect(await h.value('select points from fantasy_league_members')).toBe(18);
  });
});

describe('country breaks', () => {
  /** Squads per country, all created in gameweek 1. */
  async function countries(sizes: Record<string, number>, minimum = 2) {
    await h.rows(
      `update app_config set value = value || jsonb_build_object('country_min_squads', $1::int) where key = 'social'`,
      minimum,
    );
    const squads: Record<string, number[]> = {};
    for (const [country, size] of Object.entries(sizes)) {
      squads[country] = [];
      for (let i = 0; i < size; i++) squads[country].push((await newManager({ country })).squad);
    }
    return squads;
  }
  /** Finishes gameweeks from..to. `scores` gives a squad's points in a gameweek. */
  async function playWeeks(
    from: number,
    to: number,
    scores: (squad: number, week: number) => number = () => 10,
  ) {
    for (let week = from; week <= to; week++) {
      for (const { id } of await h.rows<{ id: string }>('select id from squads'))
        await setScore(Number(id), week, scores(Number(id), week));
      await roll(week);
      await finalise(week);
    }
  }
  /** A break of nine days that starts when this gameweek closes. */
  const breakAfter = (week: number, matches = 2, days = 8) =>
    h.value(
      `insert into international_breaks (season_id, starts_on, ends_on, matches)
       select season_id, (closes_at at time zone 'UTC')::date, (closes_at at time zone 'UTC')::date + $3::int, $2
       from gameweeks where id = $1 returning id`,
      week,
      matches,
      days,
    );
  const open = (week: number) => h.value('select open_country_break($1)', week);
  const reveal = () =>
    h.rows(`update country_matches set kicks_off_at = now() - interval '1 minute'`);
  const change = (squad: number, week: number) =>
    h.rows(
      `insert into squad_changes (squad_id, gameweek_id, kind) values ($1, $2, 'transfer')`,
      squad,
      week,
    );
  const counting = (week: number) =>
    h.rows(
      `select counts_for country, count(*)::int squads from squad_gameweeks
       where gameweek_id = $1 and counts_for is not null group by 1 order by 1`,
      week,
    );
  const matches = () =>
    h.rows(`select round, gameweek_id week, home_country home, away_country away,
              home_points::float hp, away_points::float ap from country_matches order by id`);

  it('start only in the week before a break, once', async () => {
    await countries({ BR: 2, US: 2 });
    await playWeeks(1, 3);
    await breakAfter(3);
    await h.expectError('GAMEWEEK_STATE', 'select open_country_break(4)');
    expect(await open(2)).toBe(0);
    expect(await open(3)).toBe(2); // two rounds, one match each
    expect(await open(3)).toBe(0);
    expect((await matches()).map((m) => [m.round, m.week])).toEqual([
      [1, 2],
      [2, 3],
    ]);
  });

  it('decide each round by the scores of one gameweek before the break', async () => {
    const squads = await countries({ BR: 2, NG: 3, US: 2 });
    const [br, ng, us] = [squads['BR'] ?? [], squads['NG'] ?? [], squads['US'] ?? []];
    await playWeeks(1, 2, (squad, week) => {
      if (week === 1) return 0;
      if (squad === br[0]) return 10;
      if (squad === br[1]) return 20;
      return squad === ng[2] ? 33 : ng.includes(squad) ? 30 : us.includes(squad) ? 15 : 0;
    });
    await breakAfter(2, 1);
    expect(await open(2)).toBe(2);
    // By name there is BR v NG first. US plays the average: (15 + 31 + 15) / 3.
    const expected = [
      { round: 1, week: 2, home: 'BR', away: 'NG', hp: 15, ap: 31 },
      { round: 1, week: 2, home: 'US', away: null, hp: 15, ap: 20.3 },
    ];
    expect(await matches()).toEqual(expected);
    await h.rows('select resolve_country_week(2)');
    expect(await matches()).toEqual(expected);
    await reveal();
    expect(
      await h.rows('select country, points, won, drawn, lost from country_standings order by 1'),
    ).toEqual([
      { country: 'BR', points: 0, won: 0, drawn: 0, lost: 1 },
      { country: 'NG', points: 3, won: 1, drawn: 0, lost: 0 },
      { country: 'US', points: 0, won: 0, drawn: 0, lost: 1 },
    ]);
  });

  it('spread the rounds like real match days', async () => {
    await countries({ BR: 2, US: 2 });
    await playWeeks(1, 4);
    const id = await breakAfter(4, 4, 15); // 20 September to 5 October 2027
    await h.rows(
      `update gameweeks set closes_at = '2027-09-20 10:00+00', opens_at = '2027-09-13 10:00+00' where id = 4`,
    );
    await h.rows(
      `update international_breaks set starts_on = '2027-09-20', ends_on = '2027-10-05' where id = $1`,
      id,
    );
    await open(4);
    expect(
      await h.rows(
        `select to_char(kicks_off_at at time zone 'UTC', 'Dy DD Mon HH24:MI') t from country_matches order by kicks_off_at`,
      ),
    ).toEqual(
      ['Thu 23 Sep', 'Mon 27 Sep', 'Fri 01 Oct', 'Tue 05 Oct'].map((d) => ({ t: `${d} 18:00` })),
    );
  });

  it('keep every result secret until its kickoff', async () => {
    const squads = await countries({ BR: 2, US: 2 });
    await playWeeks(1, 2);
    await breakAfter(2);
    await open(2);
    await h.rows(`update country_matches set kicks_off_at = case round when 1 then now() - interval '1 minute'
      else now() + interval '1 minute' end`);
    await h.actAs(
      await h.value<string>('select user_id from squads where id = $1', at(squads['BR'] ?? [], 0)),
    );
    await h.rows('set local role authenticated');
    expect(
      await h.rows(
        `select round, counts_for, home_points::float hp, away_points::float ap from get_my_country_matches()`,
      ),
    ).toEqual([
      { round: 1, counts_for: 'BR', hp: 10, ap: 10 },
      { round: 2, counts_for: 'BR', hp: null, ap: null },
    ]);
    expect(await h.rows('select country, played from country_standings order by 1')).toEqual([
      { country: 'BR', played: 1 },
      { country: 'US', played: 1 },
    ]);
    await h.expectError('permission denied', 'select * from country_matches');
    await h.expectError('permission denied', 'select open_country_break(2)');
    await h.expectError('permission denied', `update profiles set country_code = 'US'`);
    expect(await h.value('select count(*) from squad_gameweeks where counts_for is not null')).toBe(
      2,
    ); // the own squad, in two gameweeks
    await h.rows('reset role');
    // Someone who does not count sees no matches, but the table.
    await h.actAs(await h.createUser());
    await h.rows('set local role authenticated');
    expect(await h.rows('select * from get_my_country_matches()')).toEqual([]);
    expect(await h.value('select count(*) from country_standings')).toBe(2);
    await h.rows('reset role');
  });

  it('put small countries together, and leave out a rest that is too small', async () => {
    await countries({ BR: 20, NG: 19, SE: 1, US: 20 }, 20);
    await playWeeks(1, 1);
    await breakAfter(1, 1);
    expect(await open(1)).toBe(2);
    expect(await counting(1)).toEqual([
      { country: 'BR', squads: 20 },
      { country: 'US', squads: 20 },
      { country: 'WORLD', squads: 20 },
    ]);
    await h.rows('update squad_gameweeks set counts_for = null');
    await h.rows('delete from country_matches');
    await h.rows('update international_breaks set opened_at = null');
    await h.rows(`delete from profiles where country_code = 'SE'`);
    await open(1);
    expect(await counting(1)).toHaveLength(2);
  });

  it('leave out inactive and banned users, and users without a country', async () => {
    const squads = await countries({ BR: 4, US: 2, NG: 2 });
    await playWeeks(1, 5);
    // Everyone joined in gameweek 1. Only a change since gameweek 2 keeps them active.
    const br = squads['BR'] ?? [];
    for (const [i, week] of [2, 5, 1, 5].entries()) await change(at(br, i), week);
    for (const squad of [...(squads['US'] ?? []), ...(squads['NG'] ?? [])]) await change(squad, 3);
    await h.rows(`update profiles set country_code = null where country_code = 'NG'`);
    await h.rows(
      'update profiles set is_banned = true where user_id = (select user_id from squads where id = $1)',
      at(br, 3),
    );
    await breakAfter(5);
    await open(5);
    expect(await counting(5)).toEqual([
      { country: 'BR', squads: 2 },
      { country: 'US', squads: 2 },
    ]);
  });

  it('let a user change country once a season, and never in a running break', async () => {
    const squads = await countries({ BR: 3, US: 2 });
    await playWeeks(1, 1);
    await breakAfter(1, 1);
    await open(1);
    await h.actAs(
      await h.value<string>('select user_id from squads where id = $1', at(squads['BR'] ?? [], 0)),
    );
    const change_ = (country: string) => h.value('select change_country($1)', country);
    await h.expectError('COUNTRY_INVALID', 'select change_country($1)', 'usa');
    await change_('BR'); // no change
    await change_('US');
    await h.expectError('COUNTRY_LOCKED', 'select change_country($1)', 'NG');
    expect(await counting(1)).toEqual([
      { country: 'BR', squads: 3 },
      { country: 'US', squads: 2 },
    ]);
    await playWeeks(2, 2);
    await breakAfter(2, 1);
    await open(2);
    expect(await counting(2)).toEqual([
      { country: 'BR', squads: 2 },
      { country: 'US', squads: 3 },
    ]);
  });

  // With 6 teams (5 countries play the average as well) three rounds can always be free of repeats.
  // From 10 on, no four rounds before can block a fifth.
  it.each([
    [5, 3],
    [6, 3],
    [10, 6],
  ])(
    'with %i countries nobody repeats a match within 4 rounds, for %i rounds',
    async (n, rounds) => {
      const codes = ['AR', 'BR', 'CL', 'DE', 'EG', 'FR', 'GH', 'HR', 'IE', 'JP'].slice(0, n);
      await countries(Object.fromEntries(codes.map((code) => [code, 2])));
      await h.rows(
        `update app_config set value = value || '{"country_active_gameweeks": 30}' where key = 'social'`,
      );
      // Two breaks, so that the second has to respect the first.
      const first = Math.ceil(rounds / 2);
      await playWeeks(1, first, (squad) => squad % 7);
      await breakAfter(first, first);
      expect(await open(first)).toBe(first * Math.ceil(n / 2));
      await reveal();
      await playWeeks(first + 1, rounds, (squad) => squad % 5);
      await breakAfter(rounds, rounds - first);
      expect(await open(rounds)).toBe((rounds - first) * Math.ceil(n / 2));
      expect(
        await h.value(`with m as (select gameweek_id, least(home_country, coalesce(away_country, '')) a,
          greatest(home_country, coalesce(away_country, '')) b from country_matches)
        select count(*) from m x join m y using (a, b)
        where y.gameweek_id between x.gameweek_id + 1 and x.gameweek_id + 4`),
      ).toBe(0);
    },
  );

  it('give the winners of the season a badge, after enough matches', async () => {
    const squads = await countries({ BR: 2, US: 2 });
    const us = squads['US'] ?? [];
    await playWeeks(1, 2, (squad) => (us.includes(squad) ? 20 : 10));
    await breakAfter(2);
    await open(2);
    await h.rows(
      `update app_config set value = value || '{"country_title_matches": 2}' where key = 'social'`,
    );
    expect(await h.value('select award_country_title(1)')).toBe(0); // nothing was played yet
    await reveal();
    await h.rows(
      'update squad_gameweeks set counts_for = null where squad_id = $1 and gameweek_id = 1',
      at(us, 0),
    );
    expect(await h.value('select award_country_title(1)')).toBe(1);
    expect(await h.value('select award_country_title(1)')).toBe(0);
  });

  it('move a theme week out of the way', async () => {
    await breakAfter(2, 4, 15); // gameweeks 3 and 4
    expect(
      await h.rows('select number from gameweeks where is_break_gameweek(id) order by 1'),
    ).toEqual([{ number: 3 }, { number: 4 }]);
    for (const week of [1, 2, 3]) {
      await roll(week);
      await h.rows('select create_theme_weeks()');
    }
    expect(
      await h.rows(`select start_gameweek week, rule->>'theme' theme from fantasy_leagues`),
    ).toEqual([{ week: 5, theme: 'under_21' }]);
  });
});

describe('co-managers', () => {
  const invite = async (squad: number) =>
    h.value<string>('select code from invite_co_manager($1)', squad);
  const accept = (code: string) => h.value('select accept_co_manager_invite($1)', code);
  /** Ada's squad with Bob as co-manager. Acts as Bob. */
  async function shared() {
    const squad = await createSquad();
    const code = await invite(squad);
    const bob = await h.createUser();
    await h.actAs(bob);
    expect(await accept(` ${code.toLowerCase()} `)).toBe(squad);
    return { squad, bob, code };
  }

  it('can do everything with the players, and the log says who did', async () => {
    const team = h.team();
    const { squad, bob } = await shared();
    await h.value(
      LINEUP,
      squad,
      swapped(team, 1, 12),
      at(team, 9),
      at(team, 5),
      await version(squad),
    );
    await h.value(
      'select activate_chip($1, $2, $3, $4)',
      squad,
      'bench_boost',
      null,
      await version(squad),
    );
    await h.value(
      'select make_transfers($1, $2, $3, $4)',
      squad,
      [at(team, 13)],
      [h.player(16, 'MID')],
      await version(squad),
    );
    const name = await h.value<string>('select username from profiles where user_id = $1', bob);
    // One transaction has one time, so these changes are one line.
    expect(await h.rows('select username, kinds from get_squad_log($1)', squad)).toEqual([
      { username: name, kinds: ['chip', 'lineup', 'transfer'] },
    ]);
    // Jobs change lineups too, but nobody did it.
    await h.rows(
      `select set_config('request.jwt.claim.sub', '', true), set_config('request.jwt.claims', '', true)`,
    );
    await h.rows(
      'update squad_gameweeks set captain_id = vice_captain_id, vice_captain_id = captain_id',
    );
    expect(await h.value('select count(*) from squad_changes')).toBe(3);
  });

  it('see the squad but own nothing else', async () => {
    const { squad, bob } = await shared();
    await h.rows('set local role authenticated');
    expect(await h.value('select id from squads')).toBe(squad);
    expect(await h.value('select count(*) from lineup_players')).toBe(15);
    expect(
      await h.rows(
        'select username is not null named, is_owner from get_squad_managers($1)',
        squad,
      ),
    ).toEqual([
      { named: true, is_owner: true },
      { named: true, is_owner: false },
    ]);
    await h.expectError('permission denied', 'select * from squad_invites');
    await h.expectError('SQUAD_NOT_FOUND', 'select invite_co_manager($1)', squad);
    await h.expectError('SQUAD_NOT_FOUND', `select create_private_league('Mine', 5)`);
    await h.rows('reset role');
    await h.expectError(
      'ALREADY_CO_MANAGER',
      'select create_squad($1, $2, $3, $4)',
      'Second',
      h.team(),
      at(h.team(), 9),
      at(h.team(), 5),
    );
    expect(bob).toBeTruthy();
  });

  it('need a fresh invite, and no squad of their own', async () => {
    const squad = await createSquad();
    const old = await invite(squad);
    const code = await invite(squad);
    const bob = await newManager();
    await h.expectError('INVITE_INVALID', 'select accept_co_manager_invite($1)', old);
    await h.expectError('ALREADY_HAS_SQUAD', 'select accept_co_manager_invite($1)', code);
    await h.actAs(ada);
    await h.expectError('ALREADY_HAS_SQUAD', 'select accept_co_manager_invite($1)', code);
    await h.actAs(await h.createUser());
    await h.rows(`update squad_invites set expires_at = now() - interval '1 second'`);
    await h.expectError('INVITE_INVALID', 'select accept_co_manager_invite($1)', code);
    await h.rows(`update squad_invites set expires_at = now() + interval '1 second'`);
    await accept(code);
    await h.actAs(await h.createUser());
    await h.expectError('INVITE_INVALID', 'select accept_co_manager_invite($1)', code);
    await h.actAs(ada);
    await h.expectError('CO_MANAGER_EXISTS', 'select invite_co_manager($1)', squad);
    expect(bob.squad).toBeGreaterThan(0);
  });

  it('lose access when removed, and can then have a squad', async () => {
    const { squad, bob } = await shared();
    await h.actAs(await h.createUser());
    await h.expectError('SQUAD_NOT_FOUND', 'select remove_co_manager($1)', squad);
    await h.expectError('SQUAD_NOT_FOUND', LINEUP, squad, h.team(), 1, 2, 1);
    await h.actAs(ada);
    await h.value('select remove_co_manager($1)', squad);
    await h.actAs(bob);
    await h.expectError(
      'SQUAD_NOT_FOUND',
      LINEUP,
      squad,
      h.team(),
      at(h.team(), 9),
      at(h.team(), 5),
      1,
    );
    await h.rows('set local role authenticated');
    expect(await h.value('select count(*) from squads')).toBe(0);
    expect(await h.rows('select * from get_squad_log($1)', squad)).toEqual([]);
    await h.rows('reset role');
    await createSquad();
  });

  it('take over when the owner deletes the account', async () => {
    const { squad, bob } = await shared();
    const cy = await newManager();
    const id = await league(ada, [cy.user]);
    await roll(1);
    await h.rows('delete from auth.users where id = $1', ada);
    expect(await h.value<string>('select user_id from squads where id = $1', squad)).toBe(bob);
    expect(
      await h.value<string>('select owner_user_id from fantasy_leagues where id = $1', id),
    ).toBe(bob);
    expect(await h.value('select count(*) from h2h_matches where away_squad_id is null')).toBe(0);
    await h.actAs(bob);
    await invite(squad); // now the owner
    await h.rows('delete from auth.users where id = $1', bob);
    expect(await h.value('select count(*) from squads where id = $1', squad)).toBe(0);
  });

  it('stop a squad whose owner or co-manager is banned', async () => {
    const { squad, bob } = await shared();
    await h.rows('update profiles set is_banned = true where user_id = $1', ada);
    await h.expectError('ACCOUNT_SUSPENDED', LINEUP, squad, h.team(), 1, 2, 1);
    await h.rows('update profiles set is_banned = user_id = $1', bob);
    await h.expectError('ACCOUNT_SUSPENDED', LINEUP, squad, h.team(), 1, 2, 1);
  });

  it('both receive what the squad wins', async () => {
    const { squad } = await shared();
    await h.actAs(ada);
    const id =
      await h.value(`insert into fantasy_leagues (season_id, kind, name, start_gameweek, end_gameweek, rule)
      values (1, 'event', 'Theme', 1, 1, '{"best_of": 5}') returning id`);
    await h.value('select join_league(p_fantasy_league_id => $1)', id);
    await givePoints(at(h.team(), 9), 1, 5);
    await score(squad, 1);
    await finalise(1);
    expect(await h.value('select finish_theme_week(1)')).toBe(2);
  });
});

/** These need several connections, so their data is really stored and then removed. */
describe('two people at the same moment', () => {
  let clients: pg.Client[];
  let users: string[];
  let season: number;

  beforeEach(async () => {
    await h.close(); // its locks would block the others
    clients = await Promise.all(
      [0, 1, 2].map(async () => {
        const client = new pg.Client({ connectionString: DATABASE_URL });
        await client.connect();
        return client;
      }),
    );
    const db = at(clients, 0);
    users = [randomUUID(), randomUUID(), randomUUID()];
    season =
      (
        await db.query<{ id: number }>(`insert into seasons (name, status, starts_at, long_stop_at)
        values ('Race', 'upcoming', now(), now() + interval '1 day') returning id`)
      ).rows.map((row) => row.id)[0] ?? 0;
    await db.query(
      `insert into gameweeks (season_id, number, opens_at, closes_at) values ($1, 1, now(), now() + interval '1 day')`,
      [season],
    );
    for (const id of users) {
      await db.query('insert into auth.users (id) values ($1)', [id]);
      await db.query(`insert into profiles (user_id, username, is_16_plus) values ($1, $2, true)`, [
        id,
        `r${id.slice(0, 8)}`,
      ]);
    }
  });
  afterEach(async () => {
    const db = at(clients, 0);
    for (const id of users) await db.query('delete from auth.users where id = $1', [id]);
    await db.query('delete from gameweeks where season_id = $1', [season]);
    await db.query('delete from seasons where id = $1', [season]);
    await Promise.all(clients.map((client) => client.end()));
    h = await Harness.open(); // closed again by the outer hook
  });

  const as = async (client: pg.Client, user: string, sql: string, args: unknown[]) => {
    await client.query(
      `select set_config('request.jwt.claim.sub', $1, false),
      set_config('request.jwt.claims', $2, false)`,
      [user, JSON.stringify({ sub: user })],
    );
    return client.query(sql, args);
  };
  const addSquad = `insert into squads (user_id, season_id, name, bank, joined_gameweek_id)
    values ($1, $2, 'Race', 0, (select id from gameweeks where season_id = $2)) returning id`;
  const squadsOf = async (user: string) =>
    Number(
      (
        await at(clients, 0).query<{ n: string }>(
          `select (select count(*) from squads where user_id = $1)
                + (select count(*) from squad_co_managers where user_id = $1) n`,
          [user],
        )
      ).rows.map((row) => row.n)[0],
    );

  it('never gives one person two squads', async () => {
    const [ada_, bob, cy] = users as [string, string, string];
    const codes: string[] = [];
    for (const owner of [ada_, cy]) {
      const squad = (
        await at(clients, 0).query<{ id: string }>(addSquad, [owner, season])
      ).rows.map((row) => row.id)[0];
      const made = await as(at(clients, 0), owner, 'select code from invite_co_manager($1)', [
        squad,
      ]);
      codes.push((made.rows[0] as { code: string }).code);
    }
    const accept = 'select accept_co_manager_invite($1)';
    const results = await Promise.allSettled([
      as(at(clients, 0), bob, accept, [codes[0]]),
      as(at(clients, 1), bob, accept, [codes[1]]),
      as(at(clients, 2), bob, addSquad, [bob, season]),
    ]);
    expect(results.filter((r) => r.status === 'fulfilled')).toHaveLength(1);
    expect(await squadsOf(bob)).toBe(1);
  });
});
