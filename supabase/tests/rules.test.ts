import { afterEach, beforeEach, describe, expect, it } from 'vitest';
import { at, Harness, swapped } from './harness.ts';

const CREATE = 'select create_squad($1, $2, $3, $4)';
const TRANSFER = 'select make_transfers($1, $2, $3, $4)';
const LINEUP = 'select save_lineup($1, $2, $3, $4, $5)';
const CHIP = 'select activate_chip($1, $2, $3, $4)';

let h: Harness;
let userId: string;

beforeEach(async () => {
  h = await Harness.open();
  await h.seedFootball();
  userId = await h.createUser();
  await h.actAs(userId);
});
afterEach(() => h.close());

const create = (team: number[], name = 'Test squad') =>
  h.value(CREATE, name, team, at(team, 9), at(team, 5));
const version = (squad: number) => h.value('select version from squads where id = $1', squad);
const transfer = async (squad: number, out: number[], into: number[]) =>
  h.value<{ hit_points: number; free_transfers: number; bank: number }>(
    TRANSFER,
    squad,
    out,
    into,
    await version(squad),
  );
const roll = (from: number) => h.value('select roll_gameweek($1, $2)', from, from + 1);
/** Club 16 plays club 17 and has kicked off. */
const kickOff = (gameweek: number) =>
  h.rows(
    `insert into fixtures (provider_id, league_season_id, gameweek_id, home_club_id, away_club_id, kickoff_at, status)
     values ($1, 1, $2, 16, 17, now() - interval '1 hour', 'live')`,
    900 + gameweek,
    gameweek,
  );
const givePoints = (player: number, gameweek: number, points: number) =>
  h.rows('insert into player_gameweek_points values ($1, $2, $3, 90, 1)', player, gameweek, points);

describe('create_squad', () => {
  it('stores a legal squad and the money left', async () => {
    const squad = await create(h.team());
    expect(await h.value('select bank from squads where id = $1', squad)).toBe(10);
  });

  it('rejects illegal squads', async () => {
    const team = h.team();
    const [captain, vice] = [at(team, 9), at(team, 5)];
    const fourFromOneClub = [at(team, 0), 0, 1, 2].map((v, i) =>
      i === 0 ? v : h.player(1, 'DEF', v),
    );
    await h.expectError(
      'CLUB_LIMIT',
      CREATE,
      'Test',
      [...fourFromOneClub, ...team.slice(4)],
      captain,
      vice,
    );
    await h.expectError(
      'SQUAD_COMPOSITION',
      CREATE,
      'Test',
      [...team.slice(0, 14), h.player(16, 'MID')],
      captain,
      vice,
    );
    await h.expectError('SQUAD_SIZE', CREATE, 'Test', team.slice(0, 14), captain, vice);
    await h.expectError('CAPTAIN_NOT_STARTING', CREATE, 'Test', team, at(team, 14), vice);
    await h.rows('update players set current_price = 15 where id = any($1)', [
      at(team, 9),
      at(team, 8),
    ]);
    await h.expectError('OVER_BUDGET', CREATE, 'Test', team, captain, vice);
  });

  it('allows one squad per season', async () => {
    await create(h.team());
    await h.expectError(
      'squads_user_id_season_id_key',
      CREATE,
      'Again',
      h.team(),
      at(h.team(), 9),
      at(h.team(), 5),
    );
  });
});

describe('make_transfers', () => {
  it('is free in the first gameweek and passes on the armband', async () => {
    const team = h.team();
    const squad = await create(team);
    const incoming = h.player(16, 'FWD');
    expect((await transfer(squad, [at(team, 9)], [incoming])).hit_points).toBe(0);
    expect(await h.value('select captain_id from squad_gameweeks where squad_id = $1', squad)).toBe(
      incoming,
    );
  });

  it('rejects stale versions, wrong positions and locked players', async () => {
    const team = h.team();
    const squad = await create(team);
    await h.expectError('STALE_VERSION', TRANSFER, squad, [at(team, 9)], [h.player(18, 'FWD')], 99);
    await h.expectError(
      'POSITION_MISMATCH',
      TRANSFER,
      squad,
      [at(team, 9)],
      [h.player(18, 'MID')],
      1,
    );
    await kickOff(1);
    await h.expectError('PLAYER_LOCKED', TRANSFER, squad, [at(team, 9)], [h.player(17, 'FWD')], 1);
  });

  it('spends free transfers first, then charges 4 points, and pays out half the profit', async () => {
    const team = h.team();
    const squad = await create(team);
    await roll(1);
    expect(await h.value('select free_transfers from squads where id = $1', squad)).toBe(2);
    const defenders = [0, 1, 2].map((i) => h.player(17, 'DEF', i));
    const first = await transfer(squad, team.slice(1, 4), defenders);
    expect([first.hit_points, first.free_transfers]).toEqual([4, 0]);
    await h.rows('update players set current_price = 7.3 where id = $1', at(team, 9));
    await transfer(squad, [at(team, 9)], [h.player(18, 'FWD')]);
    expect(await h.value('select sell_price from transfers order by id desc limit 1')).toBe(6.6);
    expect(
      await h.value(
        'select hit_points from squad_gameweeks where squad_id = $1 and gameweek_id = 2',
        squad,
      ),
    ).toBe(8);
  });

  it('uses relief transfers for players in dormant leagues', async () => {
    const team = h.team();
    const squad = await create(team);
    await roll(1);
    await h.rows(`update leagues set activity = 'ended' where id = 2`);
    await h.value('select grant_relief_transfers(2::smallint)');
    expect(await h.value('select relief_transfers from squads where id = $1', squad)).toBe(3);
    const result = await transfer(squad, [at(team, 10)], [h.player(1, 'FWD')]);
    expect([result.hit_points, result.free_transfers]).toEqual([0, 2]);
    expect(await h.value('select relief_transfers from squads where id = $1', squad)).toBe(2);
  });
});

describe('save_lineup', () => {
  it('allows legal swaps only', async () => {
    const team = h.team();
    const squad = await create(team);
    const threeFiveTwo = swapped(team, 4, 13);
    await h.value(LINEUP, squad, threeFiveTwo, at(team, 9), at(team, 5), 1);
    const twoDefenders = swapped(threeFiveTwo, 3, 14);
    await h.expectError(
      'INVALID_FORMATION',
      LINEUP,
      squad,
      twoDefenders,
      at(team, 9),
      at(team, 5),
      2,
    );
  });

  it('freezes locked players and a locked captain', async () => {
    const team = h.team();
    team[9] = h.player(16, 'FWD');
    const squad = await create(team);
    await kickOff(1);
    await h.expectError('CAPTAIN_LOCKED', LINEUP, squad, team, at(team, 5), at(team, 6), 1);
    await h.expectError(
      'PLAYER_LOCKED',
      LINEUP,
      squad,
      swapped(team, 9, 14),
      at(team, 10),
      at(team, 5),
      1,
    );
    await h.expectError('CHIP_TOO_LATE', CHIP, squad, 'bench_boost', null, 1);
  });
});

describe('activate_chip', () => {
  it('allows one chip per gameweek and limits Spotlight to tiers C-E', async () => {
    const team = h.team();
    const squad = await create(team);
    await h.expectError('SPOTLIGHT_INELIGIBLE', CHIP, squad, 'spotlight', at(team, 6), 1);
    await h.value(CHIP, squad, 'spotlight', at(team, 10), 1);
    await h.expectError('CHIP_ALREADY_ACTIVE', CHIP, squad, 'wildcard', null, 2);
  });
});

describe('scoring', () => {
  it('applies auto-subs, vice-captain and Spotlight, and gives the same result twice', async () => {
    const team = h.team();
    const squad = await create(team);
    await h.value(CHIP, squad, 'spotlight', at(team, 10), 1);
    // The goalkeeper, one defender and the captain do not play.
    for (const [i, id] of team.entries()) if (![0, 1, 9].includes(i)) await givePoints(id, 1, 2);
    const score = 'select score_squad_gameweek($1, 1, true)';
    // 11 players x 2, plus 2 for the vice-captain and 2 for Spotlight.
    expect(await h.value(score, squad)).toBe(26);
    expect(await h.value(score, squad)).toBe(26);
    expect(
      await h.value(
        'select count(*) from lineup_players where squad_id = $1 and was_counted',
        squad,
      ),
    ).toBe(11);
    expect(await h.value('select total_points from squads where id = $1', squad)).toBe(26);
  });

  it('counts the second-best fixture at half', async () => {
    for (const [n, away, points] of [
      [1, 2, 8],
      [2, 3, 5],
    ]) {
      const fixture = await h.value(
        `insert into fixtures (provider_id, league_season_id, gameweek_id, home_club_id, away_club_id, kickoff_at, status)
         values ($1, 1, 1, 1, $2, now(), 'finished') returning id`,
        n,
        away,
      );
      await h.rows(
        `insert into player_fixture_stats (player_id, fixture_id, club_id, minutes, source_hash)
        values (1, $1, 1, 90, 'h')`,
        fixture,
      );
      await h.rows(
        `insert into player_fixture_points values (1, $1, 1, $2, $2, '[]', 1, 1)`,
        fixture,
        points,
      );
    }
    await h.rows('select refresh_player_gameweek_points(1)');
    expect(await h.value('select points from player_gameweek_points where player_id = 1')).toBe(
      10.5,
    );
  });

  it('rolls the gameweek once only', async () => {
    const squad = await create(h.team());
    expect(await roll(1)).toBe(1);
    expect(await roll(1)).toBe(0);
    expect(await h.value('select free_transfers from squads where id = $1', squad)).toBe(2);
  });
});

describe('private leagues', () => {
  async function startLeague(members: number): Promise<{ league: number; squads: number[] }> {
    const squads = [await create(h.team())];
    const [row] = await h.rows<{ fantasy_league_id: string; invite_code: string }>(
      `select * from create_private_league('Mates', 20)`,
    );
    if (row === undefined) throw new Error('no league');
    for (let i = 1; i < members; i++) {
      await h.actAs(await h.createUser());
      squads.push(await create(h.team(i)));
      await h.value('select join_league($1)', row.invite_code);
    }
    await h.expectError(
      'LEAGUE_NOT_FOUND',
      'select start_private_league($1)',
      row.fantasy_league_id,
    );
    await h.actAs(userId);
    await h.value('select start_private_league($1)', row.fantasy_league_id);
    return { league: Number(row.fantasy_league_id), squads };
  }

  it.each([2, 5, 8])(
    'gives every one of %i members one match a week and every pairing',
    async (members) => {
      const { league } = await startLeague(members);
      const sides = `(select gameweek_id, home_squad_id s from h2h_matches where fantasy_league_id = ${league}
      union all select gameweek_id, away_squad_id from h2h_matches
      where fantasy_league_id = ${league} and away_squad_id is not null) z`;
      expect(
        await h.value(
          `select count(*) from (select 1 from ${sides} group by gameweek_id, s having count(*) > 1) y`,
        ),
      ).toBe(0);
      expect(await h.value(`select count(*) from ${sides} where gameweek_id = 2`)).toBe(members);
      const rounds = members % 2 === 0 ? members - 1 : members;
      expect(
        await h.value(
          `select count(distinct (least(home_squad_id, away_squad_id), greatest(home_squad_id, away_squad_id)))
       from h2h_matches where away_squad_id is not null and gameweek_id between 2 and $1`,
          1 + rounds,
        ),
      ).toBe((members * (members - 1)) / 2);
    },
  );

  it("keeps opponents' results when an account is deleted", async () => {
    const { squads } = await startLeague(5);
    await roll(1);
    for (const squad of squads) await h.value('select score_squad_gameweek($1, 2, true)', squad);
    await h.rows('select resolve_h2h(2)');
    const table = `select squad_id, played, won, drawn, lost, points_for from h2h_standings
      where squad_id <> ${at(squads, 0)} order by squad_id`;
    const before = await h.rows(table);
    await h.rows('delete from auth.users where id = $1', userId);
    expect(await h.rows(table)).toEqual(before);
    expect(await h.value('select count(*) from squads where id = $1', at(squads, 0))).toBe(0);
  });
});

describe('row-level security', () => {
  it('is enabled on every public table', async () => {
    expect(
      await h.rows(
        `select tablename from pg_tables where schemaname = 'public' and not rowsecurity`,
      ),
    ).toEqual([]);
  });

  it('lets a user see only their own squad and change nothing directly', async () => {
    const squad = await create(h.team());
    await kickOff(1);
    const outsider = await h.createUser();
    await h.actAs(outsider);
    await create(h.team(3));
    await h.rows('set local role authenticated');
    expect(await h.value('select count(*) from squads')).toBe(1);
    expect(await h.value('select count(*) from lineup_players')).toBe(15);
    await h.expectError('permission denied', 'update squads set bank = 99');
    await h.expectError('permission denied', 'update profiles set is_banned = false');
    await h.expectError('permission denied', 'select roll_gameweek(1, 2)');
    await h.expectError(
      'permission denied',
      `insert into user_cosmetics values ($1, 1, 'reward')`,
      outsider,
    );
    // Rivals' picks stay hidden until their club kicks off.
    const rival = await h.rows<{ player_id: string | null; is_hidden: boolean }>(
      'select * from get_rival_lineup($1, 1)',
      squad,
    );
    expect(rival).toHaveLength(15);
    expect(rival.every((r) => r.is_hidden === (r.player_id === null))).toBe(true);
    await h.rows('reset role');
  });

  it('blocks anonymous visitors', async () => {
    await h.rows('set local role anon');
    await h.expectError('permission denied', CREATE, 'Nope', [1], 1, 1);
    expect(await h.value('select count(*) from squads').catch(() => 'denied')).toBeOneOf([
      0,
      'denied',
    ]);
  });
});
