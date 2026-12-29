import type { ScoringConfig } from '../../../packages/engine/src/index.ts';
import { z } from 'zod';

const perPosition = z.object({
  GK: z.number(),
  DEF: z.number(),
  MID: z.number(),
  FWD: z.number(),
});

const lineKeys = z.enum([
  'appearance',
  'goal',
  'assist',
  'clean_sheet',
  'saves',
  'penalty_saved',
  'defensive_actions',
  'rating',
  'conceded',
  'yellow',
  'red',
  'own_goal',
  'penalty_missed',
]);

const schema = z.object({
  version: z.number().int().positive(),
  appearance: z.object({ any: z.number(), full: z.number(), full_minutes: z.number().positive() }),
  goal: perPosition,
  assist: z.number(),
  clean_sheet: perPosition,
  saves_per_point: z.number().int().positive(),
  penalty_saved: z.number(),
  defensive_actions: z.object({
    points: z.number(),
    threshold: perPosition.partial(),
  }),
  rating_bonus: z
    .array(z.tuple([z.number(), z.number()]))
    .refine((steps) => steps.every((step, i) => i === 0 || step[0] < (steps[i - 1]?.[0] ?? 0)), {
      message: 'must start with the highest rating',
    }),
  conceded_per_minus: z.number().int().positive(),
  yellow: z.number().max(0),
  red: z.number().max(0),
  own_goal: z.number().max(0),
  penalty_missed: z.number().max(0),
  fixture_factor: z.object({
    k: z.number(),
    elo_scale: z.number().positive(),
    min: z.number().positive(),
    max: z.number().positive(),
  }),
  total_multiplier: z.object({ min: z.number().positive(), max: z.number().positive() }),
  disabled_metrics: z.record(z.string(), z.array(lineKeys)),
});

/** Rejects a broken config before it can score anything. */
export function parseScoringConfig(raw: unknown, version: number): ScoringConfig {
  const result = schema.safeParse(raw);
  if (!result.success) {
    throw new Error(`Scoring config ${version} is not valid: ${z.prettifyError(result.error)}`);
  }
  if (result.data.version !== version) {
    throw new Error(`Scoring config ${version} says it is version ${result.data.version}`);
  }
  // Zod types optional keys as "or undefined". JSON never holds undefined.
  return result.data as ScoringConfig;
}
