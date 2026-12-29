import type { Database } from '../database.ts';

export type StepOutcome = 'done' | 'skipped';

/**
 * One step of a longer job. It runs exactly once: its work and its `succeeded` row are written in
 * the same transaction, and a second worker waits for the first one. A failed step runs again.
 */
export async function runStep(
  db: Database,
  job: string,
  key: string,
  work: (tx: Database) => Promise<object>,
): Promise<StepOutcome> {
  await db.query(
    `insert into job_runs (job, idempotency_key, status) values ($1, $2, 'running')
     on conflict (job, idempotency_key) do nothing`,
    [job, key],
  );
  try {
    return await db.transaction(async (tx) => {
      const [run] = await tx.query<{ status: string }>(
        `select status from job_runs where job = $1 and idempotency_key = $2 for update`,
        [job, key],
      );
      if (run?.status === 'succeeded') return 'skipped';
      const detail = await work(tx);
      await tx.query(
        `update job_runs set status = 'succeeded', detail = $3, finished_at = now()
         where job = $1 and idempotency_key = $2`,
        [job, key, JSON.stringify(detail)],
      );
      return 'done';
    });
  } catch (error) {
    await db.query(
      `update job_runs set status = 'failed', detail = $3, finished_at = now()
       where job = $1 and idempotency_key = $2 and status <> 'succeeded'`,
      [job, key, JSON.stringify({ error: error instanceof Error ? error.message : String(error) })],
    );
    throw error;
  }
}
