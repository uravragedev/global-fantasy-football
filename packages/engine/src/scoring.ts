import { clamp, roundHalfUp } from './rounding.ts';

export type Position = 'GK' | 'DEF' | 'MID' | 'FWD';

/** What one player did in one match. */
export interface PlayerStats {
  position: Position;
  minutes: number;
  goals: number;
  assists: number;
  ownGoals: number;
  penaltiesMissed: number;
  penaltiesSaved: number;
  yellowCards: number;
  /** A second yellow counts as one red and no yellow. */
  redCards: number;
  concededOnPitch: number;
  saves: number;
  /** Tackles + interceptions + clearances + shots blocked. */
  defensiveActions: number;
  /** Null when the provider has none. Never estimated. */
  rating: number | null;
}

export interface LeagueFactors {
  code: string;
  attackMult: number;
  defenceMult: number;
}

export interface EloPair {
  own: number;
  opponent: number;
}

export type LineKey =
  | 'appearance'
  | 'goal'
  | 'assist'
  | 'clean_sheet'
  | 'saves'
  | 'penalty_saved'
  | 'defensive_actions'
  | 'rating'
  | 'conceded'
  | 'yellow'
  | 'red'
  | 'own_goal'
  | 'penalty_missed'
  | 'rounding';

/** `scoring_configs.config`, docs/02 2.6. The keys are those of the stored JSON. */
export interface ScoringConfig {
  version: number;
  appearance: { any: number; full: number; full_minutes: number };
  goal: Record<Position, number>;
  assist: number;
  clean_sheet: Record<Position, number>;
  saves_per_point: number;
  penalty_saved: number;
  defensive_actions: { points: number; threshold: Partial<Record<Position, number>> };
  /** [minimum rating, points], highest first. */
  rating_bonus: [number, number][];
  conceded_per_minus: number;
  yellow: number;
  red: number;
  own_goal: number;
  penalty_missed: number;
  fixture_factor: { k: number; elo_scale: number; min: number; max: number };
  total_multiplier: { min: number; max: number };
  /** League code to the lines that its data cannot support. */
  disabled_metrics: Record<string, LineKey[]>;
}

/** One row of the points screen. `base` is before the multiplier, `points` is rounded to 0.1. */
export interface BreakdownLine {
  key: LineKey;
  /** Minutes, goals, saves and so on. For `rating` it is the rating. */
  count: number;
  base: number;
  mult: number;
  points: number;
}

export interface FixtureScore {
  /** Points without any multiplier. */
  base: number;
  points: number;
  /** Adds up to `points`. A `rounding` line is present only when it is needed. */
  breakdown: BreakdownLine[];
}

export function fixtureFactor(elo: EloPair, config: ScoringConfig): number {
  const { k, elo_scale, min, max } = config.fixture_factor;
  return roundHalfUp(clamp(1 + (k * (elo.opponent - elo.own)) / elo_scale, min, max), 2);
}

/** Fantasy points of one player in one match, docs/02 2.4. */
export function scoreFixture(
  stats: PlayerStats,
  league: LeagueFactors,
  elo: EloPair,
  config: ScoringConfig,
): FixtureScore {
  if (stats.minutes <= 0) return { base: 0, points: 0, breakdown: [] };

  const factor = fixtureFactor(elo, config);
  const total = config.total_multiplier;
  const attack = clamp(roundHalfUp(league.attackMult * factor, 2), total.min, total.max);
  const defence = clamp(roundHalfUp(league.defenceMult * factor, 2), total.min, total.max);
  const disabled = config.disabled_metrics[league.code] ?? [];

  const { position } = stats;
  const isGoalkeeper = position === 'GK';
  const isFullMatch = stats.minutes >= config.appearance.full_minutes;
  const threshold = config.defensive_actions.threshold[position];
  const ratingBonus =
    stats.rating === null
      ? 0
      : (config.rating_bonus.find(([minimum]) => Number(stats.rating) >= minimum)?.[1] ?? 0);

  const lines: Omit<BreakdownLine, 'points'>[] = [];
  const add = (key: LineKey, count: number, base: number, mult = 1) => {
    if (base !== 0 && !disabled.includes(key)) lines.push({ key, count, base, mult });
  };

  add('appearance', stats.minutes, isFullMatch ? config.appearance.full : config.appearance.any);
  add('goal', stats.goals, stats.goals * config.goal[position], attack);
  add('assist', stats.assists, stats.assists * config.assist, attack);
  if (isFullMatch && stats.concededOnPitch === 0) {
    add('clean_sheet', 1, config.clean_sheet[position], defence);
  }
  if (isGoalkeeper) {
    add('saves', stats.saves, Math.floor(stats.saves / config.saves_per_point), defence);
    add(
      'penalty_saved',
      stats.penaltiesSaved,
      stats.penaltiesSaved * config.penalty_saved,
      defence,
    );
  }
  if (threshold !== undefined && stats.defensiveActions >= threshold) {
    add('defensive_actions', stats.defensiveActions, config.defensive_actions.points, defence);
  }
  add('rating', stats.rating ?? 0, ratingBonus);
  if (isGoalkeeper || position === 'DEF') {
    const conceded = Math.floor(stats.concededOnPitch / config.conceded_per_minus);
    add('conceded', stats.concededOnPitch, -conceded);
  }
  add('yellow', stats.yellowCards, stats.yellowCards * config.yellow);
  add('red', stats.redCards, stats.redCards * config.red);
  add('own_goal', stats.ownGoals, stats.ownGoals * config.own_goal);
  add('penalty_missed', stats.penaltiesMissed, stats.penaltiesMissed * config.penalty_missed);

  // The total is rounded once, from the exact values. The lines are rounded for display.
  const points = roundHalfUp(
    lines.reduce((sum, line) => sum + line.base * line.mult, 0),
    1,
  );
  const breakdown = lines.map((line) => ({
    ...line,
    points: roundHalfUp(line.base * line.mult, 1),
  }));
  const shown = breakdown.reduce((sum, line) => sum + line.points, 0);
  const rounding = roundHalfUp(points - shown, 1);
  if (rounding !== 0) {
    breakdown.push({ key: 'rounding', count: 1, base: 0, mult: 1, points: rounding });
  }
  return { base: lines.reduce((sum, line) => sum + line.base, 0), points, breakdown };
}
