/**
 * Closes, opens and finalises gameweeks when they are due, and refreshes the standings once a day.
 *   npm run weekly            does what is due now, then stops
 *   npm run weekly -- --watch checks every minute until it is stopped
 * Needs DATABASE_URL in worker/.env: the direct Postgres connection, never the app's key.
 */
import { existsSync } from 'node:fs';
import { loadEnvFile } from 'node:process';
import { setTimeout as sleep } from 'node:timers/promises';
import { fileURLToPath } from 'node:url';
import pg from 'pg';
import { PoolDatabase } from '../src/database.ts';
import { runStep } from '../src/jobs/runStep.ts';
import { refreshStandings, runDue } from '../src/weekly/weeklyJobs.ts';

const env = fileURLToPath(new URL('../.env', import.meta.url));
if (existsSync(env)) loadEnvFile(env);
const url = process.env['DATABASE_URL'];
if (!url) {
  console.error('Missing DATABASE_URL. Copy worker/.env.example to worker/.env and fill it in.');
  process.exit(1);
}

const pool = new pg.Pool({ connectionString: url, max: 2 });
pool.on('error', (error) => console.error(`Database connection lost: ${error.message}`));
const db = new PoolDatabase(pool);
const isWatching = process.argv.includes('--watch');
let isStopping = false;
for (const signal of ['SIGINT', 'SIGTERM'] as const) process.on(signal, () => (isStopping = true));

async function tick(): Promise<void> {
  const did = await runDue(db, new Date(), {
    log: (message) => console.log(message),
    alert: (message) => console.error(`ALERT ${message}`),
  });
  const day = new Date().toISOString().slice(0, 10);
  if (new Date().getUTCHours() >= 4) {
    const outcome = await runStep(db, 'refresh_standings', day, async (tx) => ({
      squads: await refreshStandings(tx),
    }));
    if (outcome === 'done') did.push(`standings ${day}`);
  }
  if (did.length > 0 || !isWatching) console.log(did.join(', ') || 'Nothing is due.');
}

do {
  try {
    await tick();
  } catch (error) {
    // The next minute tries again and continues at the step that failed.
    console.error(`ALERT ${error instanceof Error ? error.message : String(error)}`);
    if (!isWatching) process.exitCode = 1;
  }
  if (isWatching && !isStopping) await sleep(60_000);
} while (isWatching && !isStopping);
await pool.end();
