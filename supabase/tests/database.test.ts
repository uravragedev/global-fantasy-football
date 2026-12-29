import pg from 'pg';
import { afterAll, describe, expect, it } from 'vitest';
import { PoolDatabase } from '../../worker/src/database.ts';
import { DATABASE_URL } from './harness.ts';

const pool = new pg.Pool({ connectionString: DATABASE_URL, max: 1 });
const db = new PoolDatabase(pool);
afterAll(async () => {
  await db.query('drop table if exists transaction_probe');
  await pool.end();
});

describe('PoolDatabase', () => {
  const exists = async () =>
    (
      await db.query<{ found: boolean }>(
        `select to_regclass('transaction_probe') is not null found`,
      )
    )[0]?.found;

  it('undoes everything when the work fails, and stays usable', async () => {
    await expect(
      db.transaction(async (tx) => {
        await tx.query('create table transaction_probe (id int)');
        await tx.query('select 1 / 0');
      }),
    ).rejects.toThrow('division by zero');
    expect(await exists()).toBe(false);
  });

  it('keeps finished work', async () => {
    await db.transaction((tx) => tx.query('create table transaction_probe (id int)'));
    expect(await exists()).toBe(true);
  });
});
