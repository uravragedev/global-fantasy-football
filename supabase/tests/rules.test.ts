import { afterEach, beforeEach, describe, expect, it } from 'vitest';
import { at, Harness, swapped } from './harness.ts';

const CREATE = 'select create_squad($1, $2, $3, $4)';
const TRANSFER = 'select make_transfers($1, $2, $3, $4)';
const LINEUP = 'select save_lineup($1, $2, $3, $4, $5)';
const SAVE = 'select save_squad($1, $2, $3, $4, $5, $6)';
const OPEN = 'select open_pack($1, $2::smallint, $3)';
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
      [...team.slice(0, 14), h.player(16, 'GK')],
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
  /** Swaps a bench defender for a midfielder, then asks for six midfielders to start. */
  async function create6(squad: number, lineup: number[]): Promise<number[]> {
    const next = [...lineup];
    const benchDefender = next.findIndex(
      (id, i) => i > 11 && [1, 2, 3, 4].some((d) => at(h.team(), d) === id),
    );
    next[benchDefender] = h.player(16, 'MID');
    await h.value(SAVE, squad, next, at(h.team(), 9), at(h.team(), 5), [], 3);
    return swapped(next, 1, benchDefender);
  }

  it('allows one to five players in each line', async () => {
    const team = h.team();
    const squad = await create(team);
    const threeFiveTwo = swapped(team, 4, 13);
    await h.value(LINEUP, squad, threeFiveTwo, at(team, 9), at(team, 5), 1);
    const twoDefenders = swapped(threeFiveTwo, 3, 14);
    await h.value(LINEUP, squad, twoDefenders, at(team, 9), at(team, 5), 2);
    const sixMidfielders = await create6(squad, twoDefenders);
    await h.expectError(
      'INVALID_FORMATION',
      LINEUP,
      squad,
      sixMidfielders,
      at(team, 9),
      at(team, 5),
      4,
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

describe('flexible squads', () => {
  it('accepts any outfield mix with two goalkeepers', async () => {
    const team = h.team();
    // 1 defender, 6 midfielders and 6 forwards: starts 1-5-4.
    const mix = [
      at(team, 0),
      h.player(2, 'DEF'),
      ...[3, 4, 5, 6, 7].map((club) => h.player(club, 'MID')),
      ...[8, 9, 10, 11].map((club) => h.player(club, 'FWD')),
      h.player(12, 'GK'),
      h.player(13, 'MID'),
      h.player(14, 'FWD'),
      h.player(15, 'FWD'),
    ];
    const squad = await h.value(CREATE, 'Attack', mix, at(mix, 7), at(mix, 2));
    expect(await h.value('select bank from squads where id = $1', squad)).toBe(10);
    // Benching the only defender leaves a line empty.
    await h.expectError(
      'INVALID_FORMATION',
      LINEUP,
      squad,
      swapped(mix, 1, 13),
      at(mix, 7),
      at(mix, 2),
      1,
    );
  });

  it('saves a change of position as one transfer and charges it normally', async () => {
    const team = h.team();
    const squad = await create(team);
    await roll(1);
    const next = [...team];
    next[14] = h.player(16, 'DEF');
    const save = (cards: number[], v: number) =>
      h.value<{ hit_points: number; free_transfers: number; version: number }>(
        SAVE,
        squad,
        next,
        at(team, 9),
        at(team, 5),
        cards,
        v,
      );
    expect(await save([], 2)).toMatchObject({ hit_points: 0, free_transfers: 1, version: 3 });
    // Saving the same squad again changes nothing.
    expect(await save([], 3)).toMatchObject({ hit_points: 0, free_transfers: 1 });
    expect(await h.value('select count(*) from transfers where squad_id = $1', squad)).toBe(1);
  });

  it('rejects a third goalkeeper, a fourth club-mate, a locked player and no money', async () => {
    const team = h.team();
    const squad = await create(team);
    const attempt = async (code: string, slot: number, incoming: number) => {
      const next = [...team];
      next[slot] = incoming;
      await h.expectError(code, SAVE, squad, next, at(team, 9), at(team, 5), [], 1);
    };
    await attempt('SQUAD_COMPOSITION', 14, h.player(16, 'GK'));
    await attempt('SQUAD_SIZE', 14, at(team, 13));
    const clubMates = [...team];
    [12, 13, 14].forEach((slot, i) => (clubMates[slot] = h.player(1, 'MID', i)));
    await h.expectError('CLUB_LIMIT', SAVE, squad, clubMates, at(team, 9), at(team, 5), [], 1);
    await h.rows('update squads set bank = 1.9 where id = $1', squad);
    await h.rows('update players set current_price = 8 where id = $1', h.player(18, 'MID'));
    await attempt('OVER_BUDGET', 14, h.player(18, 'MID'));
    await kickOff(1);
    await attempt('PLAYER_LOCKED', 14, h.player(17, 'MID'));
  });
});

describe('coins and packs', () => {
  let squad: number;
  let team: number[];
  const coins = () => h.value('select coins from squads where id = $1', squad);
  const setCoins = (amount: number) =>
    h.rows('update squads set coins = $1 where id = $2', amount, squad);
  /** Forces every card to one rarity. */
  const onlyRarity = (rarity: string) =>
    h.rows(
      `update app_config set value = jsonb_set(value, '{chances}',
         '{"common":0,"rare":0,"epic":0,"legendary":0}'::jsonb || jsonb_build_object($1::text, 1))
       where key = 'packs'`,
      rarity,
    );
  const open = async (pack = 1) =>
    h.value<{
      coins: number;
      was_guaranteed: boolean;
      cards: { rarity: string; player_id?: number; discount_pct?: number; coins?: number }[];
    }>(OPEN, squad, pack, await version(squad));
  const giveCard = async (player: number, discount: number) => {
    const opening = await h.value(
      `insert into pack_openings (squad_id, gameweek_id, pack_type_id, cost) values ($1, 1, 1, 100) returning id`,
      squad,
    );
    await h.rows(
      `insert into player_cards (squad_id, player_id, rarity, discount_pct, pack_opening_id)
       values ($1, $2, 'epic', $3, $4)`,
      squad,
      player,
      discount,
      opening,
    );
  };

  beforeEach(async () => {
    for (let id = 1; id <= 4; id++) {
      await h.rows('insert into pack_types values ($1, $2, $2, $1)', id, `pack${id}`);
    }
    await h.rows('insert into pack_type_leagues values (1, 1), (2, 2), (4, 1)');
    await h.value('select refresh_pack_pools(1)');
    team = h.team();
    squad = await create(team);
  });

  it('gives 100 coins at the start and takes the price of a pack', async () => {
    expect(await coins()).toBe(100);
    await onlyRarity('rare');
    const result = await open();
    expect(result.coins).toBe(0);
    expect(result.cards.map((c) => [c.rarity, c.discount_pct])).toEqual(
      Array.from({ length: 3 }, () => ['rare', 8]),
    );
    expect(new Set(result.cards.map((c) => c.player_id)).size).toBe(3);
    expect(
      await h.value('select sum(amount) from coin_transactions where squad_id = $1', squad),
    ).toBe(0);
    await h.expectError('NOT_ENOUGH_COINS', OPEN, squad, 1, await version(squad));
  });

  it('never gives a player who is already owned or held', async () => {
    await setCoins(300);
    for (let i = 0; i < 3; i++) await open();
    const clashes = `select count(*) from player_cards c join squad_players s using (squad_id, player_id)`;
    expect(await h.value(clashes)).toBe(0);
    expect(await h.value('select count(*) - count(distinct player_id) from player_cards')).toBe(0);
  });

  it('pays coins back when nobody is left in a rarity', async () => {
    await h.rows(`delete from pack_pool_players where rarity = 'legendary'`);
    await onlyRarity('legendary');
    const result = await open();
    expect(result.cards).toEqual(
      Array.from({ length: 3 }, () => ({ rarity: 'legendary', coins: 200 })),
    );
    expect(result.coins).toBe(600);
  });

  it('allows three packs a gameweek, and only the packs of that gameweek', async () => {
    await setCoins(1000);
    await h.expectError('PACK_NOT_AVAILABLE', OPEN, squad, 4, 1);
    for (let i = 0; i < 3; i++) await open();
    await h.expectError('PACK_LIMIT', OPEN, squad, 1, await version(squad));
    const packs = (gameweek: number) =>
      h.rows<{ id: number }>('select gameweek_pack_type_ids($1) id', gameweek);
    expect((await packs(1)).map((p) => p.id)).toEqual([1, 2, 3]);
    expect((await packs(2)).map((p) => p.id)).toEqual([4, 1, 2]);
  });

  it('guarantees an Epic in the sixth pack without one', async () => {
    await onlyRarity('common');
    await setCoins(100);
    await h.rows('update squads set packs_since_epic = 4 where id = $1', squad);
    expect((await open()).was_guaranteed).toBe(false);
    await setCoins(100);
    const sixth = await open();
    expect(sixth.was_guaranteed).toBe(true);
    expect(sixth.cards.map((c) => c.rarity)).toEqual(['epic', 'common', 'common']);
    expect(await h.value('select packs_since_epic from squads where id = $1', squad)).toBe(0);
  });

  it('matches the published chances', async () => {
    await h.rows(`update app_config set value = value || '{"packs_per_gameweek": 1000, "guarantee_after": 1000}'
      where key = 'packs'`);
    await setCoins(100000);
    for (let i = 0; i < 700; i++) {
      await open();
      await h.rows('update player_cards set used_at = now() where used_at is null');
    }
    const shares = await h.rows<{ rarity: string; share: number }>(
      `select rarity, (count(*) / 2100.0)::float share from player_cards group by rarity`,
    );
    const share = (rarity: string) => shares.find((s) => s.rarity === rarity)?.share ?? 0;
    // More than five standard deviations wide, so a fair draw does not fail by chance.
    for (const [rarity, chance] of [
      ['common', 0.6],
      ['rare', 0.27],
      ['epic', 0.1],
      ['legendary', 0.03],
    ] as const) {
      expect(Math.abs(share(rarity) - chance)).toBeLessThan(
        5.5 * Math.sqrt((chance * (1 - chance)) / 2100),
      );
    }
  });

  it('signs a card player at a discount without creating a resale profit', async () => {
    const star = h.player(16, 'FWD');
    await h.rows('update players set current_price = 10 where id = $1', star);
    const next = [...team];
    next[9] = star;
    await h.expectError('CARD_NOT_OWNED', SAVE, squad, next, star, at(team, 5), [star], 1);
    await giveCard(star, 11);
    await h.value(SAVE, squad, next, star, at(team, 5), [star], 1);
    // 10.0 bank + 6.0 sale - 8.9 card price.
    expect(await h.value('select bank from squads where id = $1', squad)).toBe(7.1);
    await h.value(SAVE, squad, team, at(team, 9), at(team, 5), [], 2);
    expect(await h.value('select bank from squads where id = $1', squad)).toBe(10);
    await h.expectError('CARD_NOT_OWNED', SAVE, squad, next, star, at(team, 5), [star], 3);
  });

  it('allows three card players in a squad', async () => {
    const next = [...team];
    const stars = [16, 17, 18, 19].map((club) => h.player(club, 'MID', 1));
    for (const star of stars) await giveCard(star, 5);
    stars.forEach((star, i) => (next[i === 0 ? 14 : i + 5] = star));
    const [captain, vice] = [at(team, 9), at(team, 5)];
    await h.expectError('CARD_LIMIT', SAVE, squad, next, captain, vice, stars, 1);
    await h.value(SAVE, squad, next, captain, vice, stars.slice(1), 1);
    expect(
      await h.value('select count(*) from squad_players where card_market_price is not null'),
    ).toBe(3);
  });

  it('pays gameweek coins once, by rank, and only when the gameweek is final', async () => {
    const squads = [squad];
    for (let i = 1; i <= 2; i++) {
      await h.actAs(await h.createUser());
      squads.push(await create(h.team(i)));
    }
    await h.rows('update squad_gameweeks set scored_at = now(), points = 10 * squad_id');
    await h.rows(`insert into fantasy_leagues (season_id, kind, name, owner_user_id, invite_code, start_gameweek)
      values (1, 'private_h2h', 'Mates', '${userId}', 'ABCD1234', 1)`);
    await h.rows(
      `insert into h2h_matches (fantasy_league_id, gameweek_id, home_squad_id, away_squad_id, home_points, away_points, resolved_at)
       values (1, 1, $1, $2, 10, 20, now())`,
      at(squads, 0),
      at(squads, 1),
    );
    await h.expectError('GAMEWEEK_STATE', 'select award_gameweek_coins(1)');
    await h.rows(`update gameweeks set status = 'final' where id = 1`);
    expect(await h.value('select award_gameweek_coins(1)')).toBe(3);
    expect(await h.value('select award_gameweek_coins(1)')).toBe(0);
    // Welcome 100, then 50 + 100 x share beaten, and 20 for the head-to-head win.
    expect(
      (await h.rows<{ coins: number }>('select coins from squads order by id')).map((r) => r.coins),
    ).toEqual([150, 220, 250]);
  });

  it('keeps the ledger equal to the balance and blocks direct changes', async () => {
    await open();
    expect(
      await h.value(
        `select s.coins - (select sum(amount) from coin_transactions where squad_id = s.id) from squads s where id = $1`,
        squad,
      ),
    ).toBe(0);
    await h.actAs(await h.createUser());
    await h.rows('set local role authenticated');
    expect(await h.value('select count(*) from player_cards')).toBe(0);
    expect(await h.value('select count(*) from coin_transactions')).toBe(0);
    expect(await h.value('select count(*) from pack_pool_players')).toBeGreaterThan(0);
    await h.expectError('permission denied', 'update squads set coins = 9999');
    await h.expectError('permission denied', 'delete from pack_openings');
    await h.expectError('permission denied', 'select award_gameweek_coins(1)');
    await h.expectError('SQUAD_NOT_FOUND', OPEN, squad, 1, 2);
    await h.rows('reset role');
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

describe('sign-up', () => {
  const insert = `insert into profiles (user_id, username, is_16_plus) values ($1, $2, $3)`;
  const suggest = async (taken: string) =>
    (await h.rows<{ name: string }>('select suggest_usernames($1) name', taken)).map((r) => r.name);

  it('refuses a profile without the 16+ confirmation', async () => {
    const id = '00000000-0000-4000-8000-000000000001';
    await h.rows('insert into auth.users (id) values ($1)', id);
    await h.actAs(id);
    await h.rows('set local role authenticated');
    await h.expectError('profiles_must_be_16_plus', insert, id, 'young', false);
    await h.expectError(
      'profiles_must_be_16_plus',
      'insert into profiles (user_id, username) values ($1, $2)',
      id,
      'silent',
    );
    await h.rows(insert, id, 'grown_up', true);
    await h.rows('reset role');
  });

  it('suggests three free and valid names', async () => {
    for (const taken of ['ada', 'A'.repeat(20), 'a-b c']) {
      const names = await suggest(taken);
      expect(new Set(names).size).toBe(3);
      for (const name of names) expect(name).toMatch(/^[A-Za-z0-9_]{3,20}$/);
    }
    expect(await suggest('')).toEqual([]);
    expect(await suggest('é!')).toEqual([]);
  });

  it('never suggests a used name, in any letter case', async () => {
    await h.rows(`insert into auth.users (id)
      select ('00000000-0000-4000-9000-' || lpad(n::text, 12, '0'))::uuid from generate_series(100, 999) n`);
    // Leaves only ada500 free among the names with three digits.
    await h.rows(`insert into profiles (user_id, username, is_16_plus)
      select ('00000000-0000-4000-9000-' || lpad(n::text, 12, '0'))::uuid, 'ADA' || n, true
      from generate_series(100, 999) n where n <> 500`);
    const names = await suggest('ada');
    expect(names[0]).toBe('ada500');
    expect(names.slice(1).every((name) => /^ada\d{4}$/.test(name))).toBe(true);
    expect(names).toHaveLength(3);
  });

  it('gives suggestions to signed-in users only', async () => {
    await h.rows('set local role anon');
    await h.expectError('permission denied', 'select suggest_usernames($1)', 'ada');
    await h.rows('reset role');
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
