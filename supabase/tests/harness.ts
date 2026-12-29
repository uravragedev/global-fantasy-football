import { randomUUID } from 'node:crypto';
import pg from 'pg';
import { expect } from 'vitest';
import { configV1 } from '../../packages/engine/test/gameDesign.ts';

export const DATABASE_URL =
  process.env['DATABASE_URL'] ?? 'postgresql://postgres:postgres@127.0.0.1:54322/postgres';

type Row = Record<string, unknown>;
type Position = 'GK' | 'DEF' | 'MID' | 'FWD';

/** Runs everything inside one transaction that is always rolled back. */
export class Harness {
  private constructor(readonly client: pg.Client) {}

  /** clubId -> position -> player IDs */
  readonly squadPool = new Map<number, Record<Position, number[]>>();

  static async open(): Promise<Harness> {
    const client = new pg.Client({ connectionString: DATABASE_URL });
    await client.connect();
    await client.query('begin');
    const tables = await client.query<{ tablename: string }>(
      `select tablename from pg_tables where schemaname = 'public'`,
    );
    const config = await client.query<{ key: string; value: unknown }>(
      'select key, value from app_config',
    );
    const list = tables.rows.map((r) => `public."${r.tablename}"`).join(', ');
    await client.query(`truncate ${list} restart identity cascade`);
    // Tests use the settings that the migrations ship.
    for (const { key, value } of config.rows) {
      await client.query('insert into app_config (key, is_public, value) values ($1, true, $2)', [
        key,
        JSON.stringify(value),
      ]);
    }
    return new Harness(client);
  }

  async close(): Promise<void> {
    await this.client.query('rollback');
    await this.client.end();
  }

  async rows<T = Row>(sql: string, ...args: unknown[]): Promise<T[]> {
    return (await this.client.query(sql, args)).rows as T[];
  }

  /** First column of the first row. Numeric strings become numbers. */
  async value<T = number>(sql: string, ...args: unknown[]): Promise<T> {
    const row = (await this.rows(sql, ...args))[0];
    const raw = row === undefined ? undefined : Object.values(row)[0];
    const isNumeric = typeof raw === 'string' && /^-?\d+(\.\d+)?$/.test(raw);
    return (isNumeric ? Number(raw) : raw) as T;
  }

  async expectError(code: string, sql: string, ...args: unknown[]): Promise<void> {
    await this.client.query('savepoint attempt');
    let message = '(no error)';
    try {
      await this.client.query(sql, args);
    } catch (error) {
      message = error instanceof Error ? error.message : String(error);
    }
    await this.client.query('rollback to savepoint attempt');
    expect(message).toContain(code);
  }

  async actAs(userId: string): Promise<void> {
    await this.client.query(
      `select set_config('request.jwt.claim.sub', $1, true), set_config('request.jwt.claims', $2, true)`,
      [userId, JSON.stringify({ sub: userId, role: 'authenticated' })],
    );
  }

  async createUser(country = 'BR'): Promise<string> {
    const id = randomUUID();
    await this.rows('insert into auth.users (id) values ($1)', id);
    await this.rows(
      `insert into profiles (user_id, username, country_code, is_16_plus) values ($1, $2, $3, true)`,
      id,
      `u${id.slice(0, 8)}`,
      country,
    );
    return id;
  }

  /** 1 season, 30 gameweeks (GW1 open), 20 clubs of 15 players at 6.0M. Clubs 11-20 are tier E. */
  async seedFootball(): Promise<void> {
    await this.rows(`insert into seasons (name, status, starts_at, long_stop_at)
      values ('Test', 'active', now(), now() + interval '300 days')`);
    await this.rows(
      `insert into scoring_configs (version, config, is_active) values (1, $1, true)`,
      JSON.stringify(configV1),
    );
    await this.rows(`insert into leagues (id, provider_id, code, name, country_code, confederation,
      tier, strength, goals_per_match, attack_mult, defence_mult) values
      (1, 1, 'AAA1', 'A', 'AA', 'UEFA', 'A', 90, 2.7, 1, 1),
      (2, 2, 'EEE1', 'E', 'EE', 'CAF', 'E', 65, 2.7, 1, 1)`);
    await this
      .rows(`insert into league_seasons (provider_id, league_id, season_id, label, starts_on,
      ends_on, is_bound) values (1, 1, 1, 'x', now(), now(), true)`);
    await this.rows(`insert into gameweeks (season_id, number, opens_at, closes_at, status)
      select 1, n, now() + (n - 1) * interval '7 days' - interval '1 day',
             now() + n * interval '7 days' - interval '1 day',
             case when n = 1 then 'open' else 'upcoming' end from generate_series(1, 30) n`);
    await this.rows(`insert into clubs (provider_id, league_id, name, short_name)
      select n, case when n <= 10 then 1 else 2 end, 'c', 'c' from generate_series(1, 20) n`);
    const players = await this.rows<{ id: string; club_id: number; position: Position }>(
      `insert into players (provider_id, club_id, name, search_name, position, initial_price, current_price)
       select c.id * 100 + s, c.id, 'p', 'p',
              case when s <= 2 then 'GK' when s <= 7 then 'DEF' when s <= 12 then 'MID' else 'FWD' end, 6, 6
       from clubs c cross join generate_series(1, 15) s order by c.id, s
       returning id, club_id, position`,
    );
    for (const player of players) {
      const club = this.squadPool.get(player.club_id) ?? { GK: [], DEF: [], MID: [], FWD: [] };
      club[player.position].push(Number(player.id));
      this.squadPool.set(player.club_id, club);
    }
  }

  player(clubId: number, position: Position, index = 0): number {
    const id = this.squadPool.get(clubId)?.[position][index];
    if (id === undefined) throw new Error(`No ${position} ${index} at club ${clubId}`);
    return id;
  }

  /** A legal 4-4-2 with one player from each of 15 clubs, in slot order. */
  team(offset = 0): number[] {
    const shape: Position[] = [
      ...(['GK', 'DEF', 'DEF', 'DEF', 'DEF', 'MID', 'MID', 'MID', 'MID', 'FWD', 'FWD'] as const),
      ...(['GK', 'DEF', 'MID', 'FWD'] as const),
    ];
    return shape.map((position, i) => this.player(((i + offset) % 20) + 1, position));
  }
}

export function at<T>(list: readonly T[], index: number): T {
  const item = list[index];
  if (item === undefined) throw new Error(`Nothing at index ${index}`);
  return item;
}

/** Returns a copy with two positions exchanged. */
export function swapped(list: readonly number[], a: number, b: number): number[] {
  const copy = [...list];
  copy[a] = at(list, b);
  copy[b] = at(list, a);
  return copy;
}
