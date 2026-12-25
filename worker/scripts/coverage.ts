/**
 * P04 coverage gate. Usage: add SPORTMONKS_TOKEN to worker/.env, then `npm run coverage:report`.
 * Writes docs/coverage-report.md and saves up to 6 varied raw matches to worker/test/fixtures.
 */
import { existsSync, mkdirSync, writeFileSync } from 'node:fs';
import { loadEnvFile } from 'node:process';
import { fileURLToPath } from 'node:url';
import { CoverageClient } from '../src/coverage/client.ts';
import { launchLeagues } from '../src/coverage/launchLeagues.ts';
import { findLeague, type LeagueResult, measure, toMarkdown } from '../src/coverage/report.ts';
import { fixtureSchema, leagueSchema, type ProviderFixture } from '../src/coverage/schema.ts';

const path = (relative: string) => fileURLToPath(new URL(relative, import.meta.url));
const DAY = 86_400_000;
const WINDOW_DAYS = 99; // the API allows at most 100 days per request
const FINISHED_STATE = '5';

if (existsSync(path('../.env'))) loadEnvFile(path('../.env'));
const token = process.env['SPORTMONKS_TOKEN'];
if (!token) {
  console.error(
    'Missing SPORTMONKS_TOKEN. Copy worker/.env.example to worker/.env and fill it in.',
  );
  process.exit(1);
}

const client = new CoverageClient({ token });
const isoDay = (ms: number) => new Date(ms).toISOString().slice(0, 10);

/** Newest finished matches first. Looks back up to four windows, to cover an off-season. */
async function lastMatches(leagueId: number): Promise<{ parsed: ProviderFixture; raw: unknown }[]> {
  const found: { parsed: ProviderFixture; raw: unknown }[] = [];
  for (let i = 0; i < 4 && found.length < 10; i++) {
    const end = Date.now() - i * (WINDOW_DAYS + 1) * DAY;
    const page = await client.getPage(
      `/fixtures/between/${isoDay(end - WINDOW_DAYS * DAY)}/${isoDay(end)}`,
      {
        filters: `fixtureLeagues:${leagueId};fixtureStates:${FINISHED_STATE}`,
        include: 'events.type;lineups.details;lineups.xGLineup',
        order: 'desc',
        per_page: '10',
      },
    );
    for (const raw of page.data) found.push({ raw, parsed: fixtureSchema.parse(raw) });
  }
  return found.slice(0, 10);
}

const available = (await client.getAll('/leagues', { include: 'country' })).map((l) =>
  leagueSchema.parse(l),
);
console.log(`${available.length} leagues in this subscription.`);

const results: LeagueResult[] = [];
const samples: { label: string; raw: unknown }[] = [];
const seenEvents = new Set<string>();

for (const league of launchLeagues) {
  const match = findLeague(league, available);
  if (match === undefined) {
    const nearby = available
      .filter((l) => league.countries.includes(l.country?.name ?? ''))
      .map((l) => l.name);
    results.push({
      league,
      problem: `not in subscription${nearby.length > 0 ? ` (found: ${nearby.join(', ')})` : ''}`,
    });
    continue;
  }
  try {
    const matches = await lastMatches(match.id);
    results.push({
      league,
      providerId: match.id,
      coverage: measure(matches.map((m) => m.parsed)),
    });
    // Keep matches that contain an event type not saved yet: own goals, red cards, penalties.
    for (const { parsed, raw } of matches) {
      const codes = (parsed.events ?? []).map((e) => e.type?.code ?? '').filter(Boolean);
      const isNew = codes.some((code) => !seenEvents.has(code));
      if (samples.length < 6 && isNew) {
        for (const code of codes) seenEvents.add(code);
        samples.push({ label: `${league.code}-${parsed.id}`, raw });
        break;
      }
    }
  } catch (error) {
    results.push({
      league,
      providerId: match.id,
      problem: error instanceof Error ? error.message : String(error),
    });
  }
  console.log(`${league.code} done`);
}

mkdirSync(path('../test/fixtures'), { recursive: true });
for (const sample of samples) {
  writeFileSync(
    path(`../test/fixtures/${sample.label}.json`),
    `${JSON.stringify(sample.raw, null, 1)}\n`,
  );
}
const report = toMarkdown(results, isoDay(Date.now()), client.calls);
writeFileSync(path('../../docs/coverage-report.md'), report);
console.log(`\n${report}`);
if (results.every((r) => r.coverage === undefined || r.coverage.minutes === 0)) {
  console.error(
    'No league has minutes. The details format probably differs from schema.ts: check a saved payload.',
  );
  process.exitCode = 1;
}
