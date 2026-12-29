import type { Database } from '../database.ts';
import { runStep } from '../jobs/runStep.ts';

export interface NewPrice {
  player_id: number;
  price: number;
  fair_value: number;
  net_transfers_pct: number;
  components: object;
}

export interface WeeklyOptions {
  /** Prices for the next gameweek. P12 supplies them. Until then every player keeps his price. */
  prices?: (tx: Database, fromGameweekId: number) => Promise<NewPrice[]>;
  /** Called with things a person should look at. */
  alert?: (message: string) => void;
  log?: (message: string) => void;
  batchSize?: number;
}

export const SQUAD_BATCH = 500;
const HOUR = 3_600_000;
/** Finalisation comes 24 hours after the close. A match that is still live delays it. */
const FINALISE_AFTER = 24 * HOUR;
/** Then the feed is stuck, not the match. */
const STOP_WAITING_AFTER = 48 * HOUR;

/** Closes an open gameweek and opens the next one (docs/03 3.6). */
export async function closeGameweek(
  db: Database,
  gameweekId: number,
  options: WeeklyOptions = {},
): Promise<void> {
  const [next] = await db.query<{ id: number }>(
    `select n.id from gameweeks g join gameweeks n on n.season_id = g.season_id and n.number = g.number + 1
     where g.id = $1`,
    [gameweekId],
  );
  const step = (name: string, work: (tx: Database) => Promise<object>) =>
    runStep(db, 'close_gameweek', `${gameweekId}:${name}`, work);

  if (next === undefined) {
    // The last gameweek of the season. There is nothing to open.
    await step('done', async (tx) => {
      await tx.query(
        `update gameweeks set status = 'provisional' where id = $1 and status = 'open'`,
        [gameweekId],
      );
      return { isLast: true };
    });
    return;
  }

  await step('prices', async (tx) => {
    const write = (prices: NewPrice[]) =>
      tx.query('select write_gameweek_prices($1, $2, $3)', [
        gameweekId,
        next.id,
        JSON.stringify(prices),
      ]);
    if (options.prices !== undefined) {
      const source = options.prices;
      try {
        const count = await tx.transaction(async (nested) => {
          const prices = await source(nested, gameweekId);
          await nested.query('select write_gameweek_prices($1, $2, $3)', [
            gameweekId,
            next.id,
            JSON.stringify(prices),
          ]);
          return prices.length;
        });
        return { priced: count };
      } catch (error) {
        // Old prices are better than a closed market.
        const reason = error instanceof Error ? error.message : String(error);
        options.alert?.(`Prices of gameweek ${gameweekId} were not used: ${reason}`);
        await write([]);
        return { priced: 0, rejected: reason };
      }
    }
    await write([]);
    return { priced: 0 };
  });
  await step('activity', async (tx) => {
    const [row] = await tx.query<{ quiet: number[] }>('select refresh_league_activity() quiet');
    return { quietLeagues: row?.quiet ?? [] };
  });
  await step('packs', async (tx) => {
    await tx.query('select refresh_pack_pools($1)', [next.id]);
    return {};
  });
  await step('roll', async (tx) => {
    const [row] = await tx.query<{ squads: number }>('select roll_gameweek($1, $2) squads', [
      gameweekId,
      next.id,
    ]);
    return { squads: row?.squads ?? 0 };
  });
  await step('social', async (tx) => {
    await tx.query('select open_social_week($1)', [next.id]);
    return {};
  });
  await step('done', () => Promise.resolve({}));
  options.log?.(`Gameweek ${gameweekId} is closed and ${next.id} is open.`);
}

/** Makes the points of a closed gameweek final and gives out everything that depends on them. */
export async function finaliseGameweek(
  db: Database,
  gameweekId: number,
  options: WeeklyOptions = {},
): Promise<void> {
  const step = (name: string, work: (tx: Database) => Promise<object>) =>
    runStep(db, 'finalise_gameweek', `${gameweekId}:${name}`, work);
  const call = (name: string, sql: string) =>
    step(name, async (tx) => {
      await tx.query(sql, [gameweekId]);
      return {};
    });

  await call('players', 'select refresh_player_gameweek_points($1)');

  const batchSize = options.batchSize ?? SQUAD_BATCH;
  let last = 0;
  let total = 0;
  for (;;) {
    const squads = await db.query<{ squad_id: string }>(
      `select squad_id from squad_gameweeks where gameweek_id = $1 and squad_id > $2
       order by squad_id limit $3`,
      [gameweekId, last, batchSize],
    );
    if (squads.length === 0) break;
    const ids = squads.map((row) => Number(row.squad_id));
    last = ids[ids.length - 1] ?? last;
    await step(`squads:${last}`, async (tx) => {
      await tx.query('select score_squad_gameweek(id, $1, true) from unnest($2::bigint[]) id', [
        gameweekId,
        ids,
      ]);
      return { squads: ids.length };
    });
    total += ids.length;
    options.log?.(`Gameweek ${gameweekId}: ${total} squads are scored.`);
  }

  await call('h2h', 'select resolve_h2h($1)');
  await call(
    'final',
    `update gameweeks set status = 'final', finalised_at = now() where id = $1 and status = 'provisional'`,
  );
  await call(
    'leagues',
    `select refresh_league_points(l.id) from fantasy_leagues l join gameweeks g on g.season_id = l.season_id
     where g.id = $1 and l.kind in ('global','event') and l.status <> 'completed'
       and g.number between l.start_gameweek and coalesce(l.end_gameweek, 32767)`,
  );
  await call('leaderboards', 'select refresh_leaderboards(season_id) from gameweeks where id = $1');
  await call('coins', 'select award_gameweek_coins($1)');
  await call('social', 'select close_social_week($1)');
  // After the last gameweek the season's country gets its badge.
  await call(
    'season',
    `select award_country_title(season_id) from gameweeks g where id = $1 and not exists (
       select 1 from gameweeks o where o.season_id = g.season_id and o.status <> 'final')`,
  );
  await step('done', () => Promise.resolve({ squads: total }));
  options.log?.(`Gameweek ${gameweekId} is final.`);
}

/** Totals during the week, without auto-subs. Run once a day. */
export async function refreshStandings(db: Database): Promise<number> {
  const squads = await db.query<{ squad_id: string; gameweek_id: number }>(
    `select sg.squad_id, sg.gameweek_id from squad_gameweeks sg join gameweeks g on g.id = sg.gameweek_id
     where g.status in ('open','provisional') order by sg.gameweek_id, sg.squad_id`,
  );
  for (let i = 0; i < squads.length; i += SQUAD_BATCH) {
    const batch = squads.slice(i, i + SQUAD_BATCH);
    // The status is checked again, because the gameweek may have become final in the meantime.
    await db.query(
      `select score_squad_gameweek(x.squad_id, x.gameweek_id, false)
       from unnest($1::bigint[], $2::int[]) x(squad_id, gameweek_id)
       join gameweeks g on g.id = x.gameweek_id and g.status in ('open','provisional')`,
      [batch.map((row) => row.squad_id), batch.map((row) => row.gameweek_id)],
    );
  }
  await db.query(
    `select refresh_league_points(l.id) from fantasy_leagues l join seasons s on s.id = l.season_id
     where s.status = 'active' and l.kind in ('global','event') and l.status <> 'completed'`,
  );
  return squads.length;
}

interface DueRow {
  job: 'close' | 'finalise';
  id: number;
  due_at: Date;
  is_live: boolean;
}

/**
 * Does everything that is due by `now`, oldest first, and returns what it did. Safe to run as often
 * as you like, also after the worker was down for days.
 */
export async function runDue(
  db: Database,
  now: Date,
  options: WeeklyOptions = {},
): Promise<string[]> {
  const did: string[] = [];
  const waiting = new Set<number>();
  for (;;) {
    const due = await db.query<DueRow>(
      `select * from (
         select 'close' job, g.id, g.closes_at due_at, false is_live from gameweeks g
          where g.status in ('open','provisional') and g.closes_at <= $1
            and not exists (select 1 from job_runs where job = 'close_gameweek'
                             and idempotency_key = g.id || ':done' and status = 'succeeded')
         union all
         select 'finalise', g.id, g.closes_at + $2 * interval '1 millisecond',
                exists (select 1 from fixtures f where f.gameweek_id = g.id and f.status = 'live')
           from gameweeks g
          where g.status in ('provisional','final') and g.closes_at + $2 * interval '1 millisecond' <= $1
            and not exists (select 1 from job_runs where job = 'finalise_gameweek'
                             and idempotency_key = g.id || ':done' and status = 'succeeded')) x
       order by due_at, job`,
      [now, FINALISE_AFTER],
    );
    const next = due.find((row) => !waiting.has(row.id));
    if (next === undefined) return did;
    if (next.job === 'close') {
      await closeGameweek(db, next.id, options);
    } else {
      const lateBy = now.getTime() - next.due_at.getTime() + FINALISE_AFTER;
      if (next.is_live && lateBy < STOP_WAITING_AFTER) {
        waiting.add(next.id);
        options.alert?.(`Gameweek ${next.id} waits for a match that is still live.`);
        continue;
      }
      await finaliseGameweek(db, next.id, options);
    }
    did.push(`${next.job} ${next.id}`);
  }
}
