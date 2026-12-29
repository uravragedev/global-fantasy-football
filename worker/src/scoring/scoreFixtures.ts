import {
  scoreFixture,
  type FixtureScore,
  type Position,
  type ScoringConfig,
} from '../../../packages/engine/src/index.ts';
import type { Database } from '../database.ts';
import { runJob } from '../jobs/runJob.ts';
import { parseScoringConfig } from './configSchema.ts';

export type FixtureOutcome = 'scored' | 'removed' | 'final';

export interface FixtureReport {
  outcome: FixtureOutcome;
  players: number;
  /** Gameweeks whose player totals may have changed. */
  gameweekIds: number[];
}

export interface ScoringReport {
  scored: number;
  removed: number;
  final: number;
  failed: { fixtureId: number; error: string }[];
}

/**
 * Recomputes the points of the given fixtures from their stats, then the player totals of every
 * gameweek they touch. Safe to repeat. One broken fixture does not stop the others.
 */
export async function scoreFixtures(
  db: Database,
  fixtureIds: readonly number[],
): Promise<ScoringReport> {
  const report: ScoringReport = { scored: 0, removed: 0, final: 0, failed: [] };
  const gameweekIds = new Set<number>();
  for (const fixtureId of new Set(fixtureIds)) {
    try {
      const result = await runJob(db, 'score_fixture', String(fixtureId), (tx) =>
        scoreOne(tx, fixtureId),
      );
      report[result.outcome]++;
      if (result.outcome !== 'final') result.gameweekIds.forEach((id) => gameweekIds.add(id));
    } catch (error) {
      report.failed.push({
        fixtureId,
        error: error instanceof Error ? error.message : String(error),
      });
    }
  }
  for (const gameweekId of [...gameweekIds].sort((a, b) => a - b)) {
    await runJob(db, 'refresh_player_gameweek_points', String(gameweekId), async (tx) => {
      const [gameweek] = await tx.query<{ status: string }>(
        'select status from gameweeks where id = $1 for share',
        [gameweekId],
      );
      const isFinal = gameweek?.status === 'final';
      if (!isFinal) await tx.query('select refresh_player_gameweek_points($1)', [gameweekId]);
      return { isFinal };
    });
  }
  return report;
}

interface FixtureRow {
  gameweek_id: number | null;
  status: string;
  stats_version: number;
  home_club_id: number;
  home_elo: string;
  away_elo: string;
  league_code: string;
  attack_mult: string;
  defence_mult: string;
}

interface StatsRow {
  player_id: string;
  position: Position;
  club_id: number;
  minutes: number;
  goals: number;
  assists: number;
  own_goals: number;
  penalties_missed: number;
  penalties_saved: number;
  yellow_cards: number;
  red_cards: number;
  goals_conceded_on_pitch: number;
  saves: number;
  defensive_actions: number;
  rating: string | null;
}

async function scoreOne(tx: Database, fixtureId: number): Promise<FixtureReport> {
  // Elo is frozen at kickoff. Until that has happened the current value is used.
  const [fixture] = await tx.query<FixtureRow>(
    `select f.gameweek_id, f.status, f.stats_version, f.home_club_id,
            coalesce(f.home_elo, h.elo) home_elo, coalesce(f.away_elo, a.elo) away_elo,
            l.code league_code, l.attack_mult, l.defence_mult
     from fixtures f
     join clubs h on h.id = f.home_club_id
     join clubs a on a.id = f.away_club_id
     join league_seasons ls on ls.id = f.league_season_id
     join leagues l on l.id = ls.league_id
     where f.id = $1 for update of f`,
    [fixtureId],
  );
  if (fixture === undefined) throw new Error(`Fixture ${fixtureId} does not exist`);

  // A rescheduled match leaves its old gameweek, so that one changes too.
  const gameweeks = await tx.query<{ id: number; status: string }>(
    `select id, status from gameweeks
     where id = $1 or id in (select gameweek_id from player_fixture_points where fixture_id = $2)
     order by id for share`,
    [fixture.gameweek_id, fixtureId],
  );
  const gameweekIds = gameweeks.map((gameweek) => gameweek.id);
  if (gameweeks.some((gameweek) => gameweek.status === 'final')) {
    return { outcome: 'final', players: 0, gameweekIds };
  }

  const counts = fixture.status === 'live' || fixture.status === 'finished';
  if (!counts || fixture.gameweek_id === null) {
    await tx.query('delete from player_fixture_points where fixture_id = $1', [fixtureId]);
    return { outcome: 'removed', players: 0, gameweekIds };
  }

  const config = await configFor(tx, fixture.gameweek_id);
  const stats = await tx.query<StatsRow>(
    `select s.player_id, p.position, s.club_id, s.minutes, s.goals, s.assists, s.own_goals,
            s.penalties_missed, s.penalties_saved, s.yellow_cards, s.red_cards,
            s.goals_conceded_on_pitch, s.saves, s.rating,
            s.tackles + s.interceptions + s.clearances + s.shots_blocked defensive_actions
     from player_fixture_stats s join players p on p.id = s.player_id
     where s.fixture_id = $1 and s.minutes > 0 order by s.player_id`,
    [fixtureId],
  );
  const rows = stats.map((row) => {
    const score = scoreRow(row, fixture, config);
    return {
      player_id: row.player_id,
      base_points: score.base,
      points: score.points,
      breakdown: score.breakdown,
    };
  });

  await tx.query(
    `delete from player_fixture_points
     where fixture_id = $1 and player_id <> all($2::bigint[])`,
    [fixtureId, rows.map((row) => row.player_id)],
  );
  await tx.query(
    `insert into player_fixture_points (player_id, fixture_id, gameweek_id, base_points, points,
                                        breakdown, config_version, stats_version)
     select r.player_id, $1, $2, r.base_points, r.points, r.breakdown, $3, $4
     from jsonb_to_recordset($5::jsonb)
       r(player_id bigint, base_points numeric, points numeric, breakdown jsonb)
     on conflict (player_id, fixture_id) do update
       set gameweek_id = excluded.gameweek_id, base_points = excluded.base_points,
           points = excluded.points, breakdown = excluded.breakdown,
           config_version = excluded.config_version, stats_version = excluded.stats_version`,
    [fixtureId, fixture.gameweek_id, config.version, fixture.stats_version, JSON.stringify(rows)],
  );
  return { outcome: 'scored', players: rows.length, gameweekIds };
}

function scoreRow(row: StatsRow, fixture: FixtureRow, config: ScoringConfig): FixtureScore {
  const home = Number(fixture.home_elo);
  const away = Number(fixture.away_elo);
  const isHome = row.club_id === fixture.home_club_id;
  return scoreFixture(
    {
      position: row.position,
      minutes: row.minutes,
      goals: row.goals,
      assists: row.assists,
      ownGoals: row.own_goals,
      penaltiesMissed: row.penalties_missed,
      penaltiesSaved: row.penalties_saved,
      yellowCards: row.yellow_cards,
      redCards: row.red_cards,
      concededOnPitch: row.goals_conceded_on_pitch,
      saves: row.saves,
      defensiveActions: row.defensive_actions,
      rating: row.rating === null ? null : Number(row.rating),
    },
    {
      code: fixture.league_code,
      attackMult: Number(fixture.attack_mult),
      defenceMult: Number(fixture.defence_mult),
    },
    isHome ? { own: home, opponent: away } : { own: away, opponent: home },
    config,
  );
}

/**
 * The newest config that had started by this gameweek, so scoring an earlier week again never uses
 * newer rules. Versions above the active one are drafts.
 */
async function configFor(tx: Database, gameweekId: number): Promise<ScoringConfig> {
  const [row] = await tx.query<{ version: number; config: unknown }>(
    `select c.version, c.config from scoring_configs c
     left join gameweeks start on start.id = c.effective_gameweek_id
     where c.version <= (select version from scoring_configs where is_active)
       and (start.id is null
            or start.opens_at <= (select opens_at from gameweeks where id = $1))
     order by c.version desc limit 1`,
    [gameweekId],
  );
  if (row === undefined) throw new Error(`No scoring config for gameweek ${gameweekId}`);
  return parseScoringConfig(row.config, row.version);
}
