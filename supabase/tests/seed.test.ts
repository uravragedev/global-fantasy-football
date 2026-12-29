import pg from 'pg';
import { afterAll, beforeAll, expect, it } from 'vitest';
import { configV1, launchLeagues } from '../../packages/engine/test/gameDesign.ts';
import { DATABASE_URL } from './harness.ts';

const client = new pg.Client({ connectionString: DATABASE_URL });
beforeAll(() => client.connect());
afterAll(() => client.end());

it('seeds the season, leagues, config and demo players', async () => {
  const { rows } = await client.query(`select
    (select count(*)::int from leagues) leagues,
    (select count(*)::int from gameweeks) gameweeks,
    (select count(*)::int from clubs) clubs,
    (select count(*)::int from players) players,
    (select to_char(min(opens_at) at time zone 'UTC', 'YYYY-MM-DD HH24:MI Dy') from gameweeks) first_open,
    (select config->>'hit' from scoring_configs where is_active) hit,
    (select count(*)::int from leagues where not has_xg) without_xg,
    (select count(*)::int from pack_types) packs,
    (select count(distinct league_id)::int from pack_type_leagues) leagues_in_packs,
    (select count(*)::int from pack_type_leagues) pack_leagues`);
  expect(rows[0]).toEqual({
    leagues: 30,
    gameweeks: 45,
    clubs: 20,
    players: 300,
    first_open: '2027-08-09 10:00 Mon',
    hit: '4',
    without_xg: 4,
    packs: 9,
    leagues_in_packs: 30,
    pack_leagues: 30,
  });
});

it('seeds the scoring config and multipliers of docs/02', async () => {
  const configs = await client.query('select version, config from scoring_configs');
  expect(configs.rows).toEqual([{ version: 1, config: configV1 }]);
  const { rows } = await client.query<{ code: string; attack: number; defence: number }>(
    'select code, attack_mult::float attack, defence_mult::float defence from leagues',
  );
  expect(Object.fromEntries(rows.map((row) => [row.code, [row.attack, row.defence]]))).toEqual(
    Object.fromEntries(
      [...launchLeagues.values()].map((l) => [l.code, [l.attackMult, l.defenceMult]]),
    ),
  );
});
