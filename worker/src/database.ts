import type { Pool, PoolClient, QueryResultRow } from 'pg';

/** What a job needs from Postgres. `transaction` commits, or rolls back when `work` throws. */
export interface Database {
  query<T extends QueryResultRow>(sql: string, params?: unknown[]): Promise<T[]>;
  transaction<T>(work: (tx: Database) => Promise<T>): Promise<T>;
}

export class PoolDatabase implements Database {
  constructor(private readonly pool: Pool) {}

  async query<T extends QueryResultRow>(sql: string, params: unknown[] = []): Promise<T[]> {
    return (await this.pool.query<T>(sql, params)).rows;
  }

  async transaction<T>(work: (tx: Database) => Promise<T>): Promise<T> {
    const client = await this.pool.connect();
    try {
      await client.query('begin');
      const result = await work(new ClientDatabase(client));
      await client.query('commit');
      client.release();
      return result;
    } catch (error) {
      // A connection that cannot roll back is broken, so it is closed instead of reused.
      const broken = await client.query('rollback').then(
        () => false,
        () => true,
      );
      client.release(broken);
      throw error;
    }
  }
}

/** One open transaction. A transaction inside it is a savepoint. */
export class ClientDatabase implements Database {
  constructor(private readonly client: Pick<PoolClient, 'query'>) {}

  async query<T extends QueryResultRow>(sql: string, params: unknown[] = []): Promise<T[]> {
    return (await this.client.query<T>(sql, params)).rows;
  }

  async transaction<T>(work: (tx: Database) => Promise<T>): Promise<T> {
    await this.client.query('savepoint nested');
    try {
      const result = await work(this);
      await this.client.query('release savepoint nested');
      return result;
    } catch (error) {
      await this.client.query('rollback to savepoint nested');
      throw error;
    }
  }
}
