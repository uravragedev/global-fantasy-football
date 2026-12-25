import { z } from 'zod';

/**
 * Only the fields the coverage check reads. Request formats come from docs.sportmonks.com
 * (December 2026). The shape of `lineups[].details[]` is assumed to match `xglineup[]`
 * ({ type_id, data: { value } }) and must be confirmed on the first real run.
 */
const statistic = z.object({
  type_id: z.number(),
  data: z.object({ value: z.unknown() }).nullish(),
});

const lineupEntry = z.object({
  player_id: z.number().nullable(),
  team_id: z.number(),
  type_id: z.number(), // 11 = starter, 12 = bench
  details: z.array(statistic).nullish(),
  xglineup: z.array(statistic).nullish(),
});

const event = z.object({
  type: z.object({ code: z.string().nullish(), developer_name: z.string().nullish() }).nullish(),
});

export const fixtureSchema = z.object({
  id: z.number(),
  name: z.string().nullish(),
  starting_at: z.string().nullish(),
  lineups: z.array(lineupEntry).nullish(),
  events: z.array(event).nullish(),
});
export type ProviderFixture = z.infer<typeof fixtureSchema>;

export const leagueSchema = z.object({
  id: z.number(),
  name: z.string(),
  country: z.object({ name: z.string() }).nullish(),
});
export type ProviderLeague = z.infer<typeof leagueSchema>;

export const pageSchema = z.object({
  data: z.array(z.unknown()).default([]),
  pagination: z.object({ has_more: z.boolean() }).nullish(),
  message: z.string().optional(),
});

/** Statistic type IDs from Sportmonks' published player-statistics list. */
export const STAT = {
  minutes: 119,
  rating: 118,
  tackles: 78,
  clearances: 101,
  xg: 5304,
} as const;
