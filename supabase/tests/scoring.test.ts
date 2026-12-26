import { afterEach, beforeEach, describe, expect, it } from 'vitest';
import { configV1 } from '../../packages/engine/test/gameDesign.ts';
import { ClientDatabase } from '../../worker/src/database.ts';
import { scoreFixtures } from '../../worker/src/scoring/scoreFixtures.ts';
import { Harness } from './harness.ts';

let h: Harness;
let db: ClientDatabase;

beforeEach(async () => {
  h = await Harness.open();
  await h.seedFootball();
  await h.rows('update scoring_configs set config = $1', JSON.stringify(configV1));
  db = new ClientDatabase(h.client);
});
afterEach(() => h.close());

let nextProviderId = 1;
async function fixture(home = 1, away = 2, gameweek: number | null = 1): Promise<number> {
  return h.value(
    `insert into fixtures (provider_id, league_season_id, gameweek_id, home_club_id, away_club_id,
                           kickoff_at, status, home_elo, away_elo, stats_version)
     values ($1, 1, $2, $3, $4, now(), 'finished', 1500, 1500, 1) returning id`,
    nextProviderId++,
    gameweek,
    home,
    away,
  );
}

async function play(player: number, fixtureId: number, values: Record<string, number | null>) {
  const columns = { minutes: 90, goals_conceded_on_pitch: 1, ...values };
  const names = Object.keys(columns);
  await h.rows(
    `insert into player_fixture_stats (player_id, fixture_id, club_id, source_hash, ${names.join(', ')})
     values ($1, $2, (select club_id from players where id = $1), 'h',
             ${names.map((_, i) => `$${i + 3}`).join(', ')})
     on conflict (player_id, fixture_id) do update
       set ${names.map((name) => `${name} = excluded.${name}`).join(', ')}`,
    player,
    fixtureId,
    ...Object.values(columns),
  );
}

const pointsIn = (player: number, gameweek = 1) =>
  h.value<number | undefined>(
    'select points from player_gameweek_points where player_id = $1 and gameweek_id = $2',
    player,
    gameweek,
  );
const snapshot = () => h.rows('select * from player_fixture_points order by player_id, fixture_id');

describe('scoreFixtures', () => {
  it('saves points, breakdown and gameweek total, and repeats without a change', async () => {
    const match = await fixture();
    const scorer = h.player(1, 'FWD');
    const keeper = h.player(2, 'GK');
    await play(scorer, match, { goals: 2, rating: 8.6 });
    await play(keeper, match, { goals_conceded_on_pitch: 2, saves: 7 });
    await play(h.player(1, 'MID'), match, { minutes: 0 });

    const report = await scoreFixtures(db, [match, match]);
    expect(report).toEqual({ scored: 1, removed: 0, final: 0, failed: [] });
    expect(await pointsIn(scorer)).toBe(13); // 2 + 8 + 3
    expect(await pointsIn(keeper)).toBe(3); // 2 + 2 - 1
    const rows = await snapshot();
    expect(rows).toHaveLength(2);
    expect(rows[0]).toMatchObject({
      base_points: '13.0',
      config_version: 1,
      stats_version: 1,
      breakdown: [
        { key: 'appearance', points: 2 },
        { key: 'goal', count: 2, points: 8 },
        { key: 'rating', count: 8.6, points: 3 },
      ],
    });

    await scoreFixtures(db, [match]);
    expect(await snapshot()).toEqual(rows);
    expect(
      await h.rows(
        `select job, idempotency_key, status, finished_at is not null done from job_runs order by job`,
      ),
    ).toEqual([
      {
        job: 'refresh_player_gameweek_points',
        idempotency_key: '1',
        status: 'succeeded',
        done: true,
      },
      { job: 'score_fixture', idempotency_key: String(match), status: 'succeeded', done: true },
    ]);
  });

  it("uses each club's own Elo and the league multipliers", async () => {
    const match = await fixture();
    await h.rows('update leagues set attack_mult = 1.22 where id = 1');
    await h.rows('update fixtures set home_elo = 1450, away_elo = 1550 where id = $1', match);
    const [home, away] = [h.player(1, 'MID'), h.player(2, 'MID')];
    await play(home, match, { goals: 1 });
    await play(away, match, { goals: 1 });
    await scoreFixtures(db, [match]);
    expect(await pointsIn(home)).toBe(8.4); // 2 + 5 x 1.28
    expect(await pointsIn(away)).toBe(7.8); // 2 + 5 x 1.16
  });

  it('adds up defensive actions from four columns', async () => {
    const match = await fixture();
    const player = h.player(1, 'DEF');
    await play(player, match, { tackles: 3, interceptions: 3, clearances: 3, shots_blocked: 0 });
    await scoreFixtures(db, [match]);
    expect(await pointsIn(player)).toBe(2);
    await play(player, match, { shots_blocked: 1, tackles: 3, interceptions: 3, clearances: 3 });
    await scoreFixtures(db, [match]);
    expect(await pointsIn(player)).toBe(4);
  });

  it('follows a correction, and removes a player who did not play after all', async () => {
    const match = await fixture();
    const player = h.player(1, 'FWD');
    await play(player, match, { goals: 1 });
    await scoreFixtures(db, [match]);
    expect(await pointsIn(player)).toBe(6);
    await play(player, match, { goals: 0, assists: 1 });
    await scoreFixtures(db, [match]);
    expect(await pointsIn(player)).toBe(5);
    await play(player, match, { goals: 0, assists: 0, minutes: 0 });
    await scoreFixtures(db, [match]);
    expect(await pointsIn(player)).toBeUndefined();
    expect(await snapshot()).toEqual([]);
  });

  it.each(['abandoned', 'postponed', 'cancelled'])(
    'removes the points of an %s match',
    async (status) => {
      const match = await fixture();
      const player = h.player(1, 'FWD');
      await play(player, match, { goals: 1 });
      await scoreFixtures(db, [match]);
      await h.rows('update fixtures set status = $1 where id = $2', status, match);
      expect(await scoreFixtures(db, [match])).toMatchObject({ removed: 1 });
      expect(await pointsIn(player)).toBeUndefined();
    },
  );

  it('moves points when a match moves to another gameweek', async () => {
    const match = await fixture();
    const player = h.player(1, 'FWD');
    await play(player, match, { goals: 1 });
    await scoreFixtures(db, [match]);
    await h.rows('update fixtures set gameweek_id = 2 where id = $1', match);
    await scoreFixtures(db, [match]);
    expect(await pointsIn(player, 1)).toBeUndefined();
    expect(await pointsIn(player, 2)).toBe(6);
  });

  it('counts the second fixture of a gameweek at half', async () => {
    const player = h.player(1, 'FWD');
    const [first, second] = [await fixture(1, 2), await fixture(3, 1)];
    await play(player, first, { goals: 1 }); // 6
    await play(player, second, { assists: 1 }); // 5
    await scoreFixtures(db, [first, second]);
    expect(await pointsIn(player)).toBe(8.5);
  });

  it('leaves a final gameweek alone', async () => {
    const match = await fixture();
    const player = h.player(1, 'FWD');
    await play(player, match, { goals: 1 });
    await scoreFixtures(db, [match]);
    await h.rows(`update gameweeks set status = 'final' where id = 1`);
    await play(player, match, { goals: 3 });
    expect(await scoreFixtures(db, [match])).toMatchObject({ scored: 0, final: 1 });
    // Not even by moving the match away.
    await h.rows('update fixtures set gameweek_id = 2 where id = $1', match);
    expect(await scoreFixtures(db, [match])).toMatchObject({ final: 1 });
    expect(await pointsIn(player)).toBe(6);
  });

  it('uses the rules that applied in that gameweek', async () => {
    const add = (version: number, start: number, assist: number) =>
      h.rows(
        'insert into scoring_configs (version, config, effective_gameweek_id) values ($1, $2, $3)',
        version,
        JSON.stringify({ ...configV1, version, assist }),
        start,
      );
    await add(2, 2, 4);
    await add(3, 1, 9); // a draft
    await h.rows('update scoring_configs set is_active = false');
    await h.rows('update scoring_configs set is_active = true where version = 2');
    const [early, late] = [await fixture(1, 2, 1), await fixture(3, 1, 2)];
    const player = h.player(1, 'FWD');
    await play(player, early, { assists: 1 });
    await play(player, late, { assists: 1 });
    await scoreFixtures(db, [early, late]);
    expect(await pointsIn(player, 1)).toBe(5);
    expect(await pointsIn(player, 2)).toBe(6);
    expect((await snapshot()).map((row) => row['config_version'])).toEqual([1, 2]);
  });

  it('records a failure, keeps the old points and goes on with the next fixture', async () => {
    const match = await fixture();
    const player = h.player(1, 'FWD');
    await play(player, match, { goals: 1 });
    const report = await scoreFixtures(db, [999, match]);
    expect(report).toMatchObject({ scored: 1, failed: [{ fixtureId: 999 }] });
    expect(await h.rows(`select detail from job_runs where status = 'failed'`)).toEqual([
      { detail: { error: 'Fixture 999 does not exist' } },
    ]);

    await h.rows(`update scoring_configs set config = '{}'`);
    await play(player, match, { goals: 2 });
    const broken = await scoreFixtures(db, [match]);
    expect(broken.failed[0]?.error).toContain('Scoring config 1 is not valid');
    expect(await pointsIn(player)).toBe(6);
  });
});
