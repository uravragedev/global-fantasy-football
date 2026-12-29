import { readFileSync } from 'node:fs';
import type { LeagueFactors, Position, ScoringConfig } from '../src/index.ts';

/** Reads the rules from the document itself, so the code and the document cannot drift apart. */
const text = readFileSync(new URL('../../../docs/02-game-design.md', import.meta.url), 'utf8');

function jsonAfter(heading: string): unknown {
  const start = text.indexOf(heading);
  if (start < 0) throw new Error(`No heading "${heading}" in docs/02`);
  const block = /```json\n([\s\S]*?)```/.exec(text.slice(start))?.[1];
  if (block === undefined) throw new Error(`No JSON after "${heading}"`);
  return JSON.parse(block);
}

export const configV1 = jsonAfter('## 2.6 Scoring config') as ScoringConfig;

export interface GoldenVector {
  id: string;
  points: number;
  in: {
    position: Position;
    league: string;
    own_elo: number;
    opp_elo: number;
    minutes: number;
    goals?: number;
    assists?: number;
    conceded?: number;
    saves?: number;
    penalties_saved?: number;
    penalties_missed?: number;
    defensive_actions?: number;
    yellow?: number;
    rating: number | null;
  };
}
export const goldenVectors = jsonAfter('### Golden test vectors') as GoldenVector[];

/** Attack and defence multipliers from the launch league table in 2.5. */
export const launchLeagues = new Map<string, LeagueFactors>(
  [...text.matchAll(/^\| ([A-Z]{3}\d) \|(.*)\|$/gm)].flatMap(([, code, rest]) => {
    const cells = (rest ?? '').split('|').map((cell) => cell.trim());
    if (code === undefined || cells.length !== 9) return [];
    return [[code, { code, attackMult: Number(cells[6]), defenceMult: Number(cells[7]) }]];
  }),
);
