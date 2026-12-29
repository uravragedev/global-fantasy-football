import type { Database } from '../database.ts';

/**
 * Runs `work` in one transaction and records it in `job_runs`. Running it again with the same key
 * runs the work again, so the work itself must be idempotent.
 */
export async function runJob<T extends object>(
  db: Database,
  job: string,
  key: string,
  work: (tx: Database) => Promise<T>,
): Promise<T> {
  await db.query(
    `insert into job_runs (job, idempotency_key, status) values ($1, $2, 'running')
     on conflict (job, idempotency_key) do update
       set status = 'running', detail = '{}', started_at = now(), finished_at = null`,
    [job, key],
  );
  const finish = (status: 'succeeded' | 'failed', detail: object) =>
    db.query(
      `update job_runs set status = $3, detail = $4, finished_at = now()
       where job = $1 and idempotency_key = $2`,
      [job, key, status, JSON.stringify(detail)],
    );
  try {
    const result = await db.transaction(work);
    await finish('succeeded', result);
    return result;
  } catch (error) {
    await finish('failed', { error: error instanceof Error ? error.message : String(error) });
    throw error;
  }
}
