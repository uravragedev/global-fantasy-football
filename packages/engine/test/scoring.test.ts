import { describe, expect, it } from 'vitest';
import {
  fixtureFactor,
  roundHalfUp,
  scoreFixture,
  type LeagueFactors,
  type LineKey,
  type PlayerStats,
  type Position,
  type ScoringConfig,
} from '../src/index.ts';
import { configV1, goldenVectors, launchLeagues } from './gameDesign.ts';

const neutral: LeagueFactors = { code: 'AAA1', attackMult: 1, defenceMult: 1 };
const even = { own: 1500, opponent: 1500 };
const positions: Position[] = ['GK', 'DEF', 'MID', 'FWD'];

/** Ninety quiet minutes with one goal conceded. */
function stats(changes: Partial<PlayerStats> = {}): PlayerStats {
  return {
    position: 'MID',
    minutes: 90,
    goals: 0,
    assists: 0,
    ownGoals: 0,
    penaltiesMissed: 0,
    penaltiesSaved: 0,
    yellowCards: 0,
    redCards: 0,
    concededOnPitch: 1,
    saves: 0,
    defensiveActions: 0,
    rating: null,
    ...changes,
  };
}

const score = (changes: Partial<PlayerStats>, config: ScoringConfig = configV1) =>
  scoreFixture(stats(changes), neutral, even, config);

/** Points above a quiet match for the same position. */
const gain = (changes: Partial<PlayerStats>) =>
  score(changes).points -
  score(changes.position === undefined ? {} : { position: changes.position }).points;

const league = (code: string): LeagueFactors => {
  const found = launchLeagues.get(code);
  if (found === undefined) throw new Error(`No league ${code}`);
  return found;
};

describe('the game design document', () => {
  it('has all launch leagues and golden vectors', () => {
    expect(launchLeagues.size).toBe(30);
    expect(goldenVectors).toHaveLength(7);
  });

  it.each(goldenVectors)('golden vector $id scores $points', ({ in: input, points }) => {
    const result = scoreFixture(
      stats({
        position: input.position,
        minutes: input.minutes,
        goals: input.goals ?? 0,
        assists: input.assists ?? 0,
        // Vectors that leave it out are forwards, for whom it does not count.
        concededOnPitch: input.conceded ?? 1,
        saves: input.saves ?? 0,
        penaltiesSaved: input.penalties_saved ?? 0,
        penaltiesMissed: input.penalties_missed ?? 0,
        defensiveActions: input.defensive_actions ?? 0,
        yellowCards: input.yellow ?? 0,
        rating: input.rating,
      }),
      league(input.league),
      { own: input.own_elo, opponent: input.opp_elo },
      configV1,
    );
    expect(result.points).toBe(points);
  });

  it.each([
    ['GER1', 10.4],
    ['ENG1', 10.7],
    ['NOR1', 10.8],
    ['JPN1', 11.6],
    ['ARG1', 12.3],
    ['EGY1', 12.5],
    ['RSA1', 12.8],
  ])('the same performance in %s scores %d', (code, points) => {
    const forward = stats({ position: 'FWD', goals: 1, assists: 1, rating: 8.3 });
    expect(scoreFixture(forward, league(code), even, configV1).points).toBe(points);
  });

  it('gives the breakdown shown in docs/05 screen 3', () => {
    const { breakdown } = scoreFixture(
      stats({ minutes: 88, goals: 1, assists: 1, concededOnPitch: 0, rating: 8.4 }),
      league('EGY1'),
      { own: 1450, opponent: 1500 },
      configV1,
    );
    expect(breakdown).toEqual([
      { key: 'appearance', count: 88, base: 2, mult: 1, points: 2 },
      { key: 'goal', count: 1, base: 5, mult: 1.26, points: 6.3 },
      { key: 'assist', count: 1, base: 3, mult: 1.26, points: 3.8 },
      { key: 'clean_sheet', count: 1, base: 1, mult: 0.96, points: 1 },
      { key: 'rating', count: 8.4, base: 2, mult: 1, points: 2 },
      { key: 'rounding', count: 1, base: 0, mult: 1, points: -0.1 },
    ]);
  });
});

describe('each action', () => {
  it.each([
    ['GK', 10, 4],
    ['DEF', 6, 4],
    ['MID', 5, 1],
    ['FWD', 4, 0],
  ] as const)('%s: goal %d, clean sheet %d', (position, goal, cleanSheet) => {
    expect(gain({ position, goals: 1 })).toBe(goal);
    expect(gain({ position, assists: 1 })).toBe(3);
    expect(gain({ position, concededOnPitch: 0 })).toBe(cleanSheet);
  });

  it('pays minutes in two steps', () => {
    const at = (minutes: number) => score({ minutes }).points;
    expect([at(0), at(1), at(59), at(60), at(90)]).toEqual([0, 1, 1, 2, 2]);
  });

  it('gives a clean sheet from 60 minutes only', () => {
    const at = (minutes: number) => score({ position: 'DEF', concededOnPitch: 0, minutes }).points;
    expect([at(59), at(60)]).toEqual([1, 6]);
  });

  it('counts saves and saved penalties for goalkeepers only', () => {
    expect([2, 3, 5, 6].map((saves) => gain({ position: 'GK', saves }))).toEqual([0, 1, 1, 2]);
    expect(gain({ position: 'GK', penaltiesSaved: 1 })).toBe(5);
    expect(gain({ position: 'DEF', saves: 9, penaltiesSaved: 1 })).toBe(0);
  });

  it.each([
    ['GK', 40, 0],
    ['DEF', 9, 0],
    ['DEF', 10, 2],
    ['DEF', 25, 2],
    ['MID', 7, 0],
    ['MID', 8, 2],
    ['FWD', 8, 2],
  ] as const)('%s with %d defensive actions gains %d', (position, defensiveActions, points) => {
    expect(gain({ position, defensiveActions })).toBe(points);
  });

  it('pays ratings in three steps and nothing when there is none', () => {
    const at = (rating: number | null) => gain({ rating });
    expect([null, 7.4, 7.5, 7.9, 8, 8.4, 8.5, 10].map(at)).toEqual([0, 0, 1, 1, 2, 2, 3, 3]);
  });

  it('takes a point for every two conceded from goalkeepers and defenders', () => {
    const at = (position: Position, concededOnPitch: number) =>
      score({ position, concededOnPitch }).points;
    expect([1, 2, 3, 4].map((n) => at('GK', n))).toEqual([2, 1, 1, 0]);
    expect(at('DEF', 5)).toBe(0);
    expect(at('MID', 5)).toBe(2);
  });

  it('takes points for cards, own goals and missed penalties', () => {
    expect(gain({ yellowCards: 1 })).toBe(-1);
    expect(gain({ redCards: 1 })).toBe(-3);
    expect(gain({ ownGoals: 1 })).toBe(-2);
    expect(gain({ penaltiesMissed: 1 })).toBe(-2);
    // No multiplier on negatives.
    const harsh = { code: 'X', attackMult: 1.3, defenceMult: 1.3 };
    expect(scoreFixture(stats({ redCards: 1 }), harsh, even, configV1).points).toBe(-1);
  });
});

describe('multipliers', () => {
  it.each([
    [1950, 1800, 0.93], // 0.925 rounds up
    [1500, 1510, 1.01], // 1.005 rounds up
    [2400, 1000, 0.9],
    [1000, 2400, 1.1],
  ])('Elo %d against %d gives %d', (own, opponent, factor) => {
    expect(fixtureFactor({ own, opponent }, configV1)).toBe(factor);
  });

  it('are limited after the fixture factor', () => {
    const multOf = (attackMult: number, elo: { own: number; opponent: number }) =>
      scoreFixture(stats({ goals: 1 }), { ...neutral, attackMult }, elo, configV1).breakdown.find(
        (line) => line.key === 'goal',
      )?.mult;
    expect(multOf(1.3, { own: 1000, opponent: 2000 })).toBe(1.35);
    expect(multOf(0.85, { own: 2000, opponent: 1000 })).toBe(0.8);
  });
});

describe('config', () => {
  const busy = {
    position: 'DEF',
    goals: 1,
    assists: 1,
    concededOnPitch: 0,
    defensiveActions: 12,
    rating: 7.6,
    yellowCards: 1,
  } as const;
  const lineOf = (config: ScoringConfig, key: LineKey) =>
    score(busy, config).breakdown.find((line) => line.key === key);

  it('switches a line off for one league only', () => {
    const config = { ...configV1, disabled_metrics: { AAA1: ['defensive_actions' as const] } };
    expect(lineOf(config, 'defensive_actions')).toBeUndefined();
    const other = scoreFixture(stats(busy), { ...neutral, code: 'BBB1' }, even, config);
    expect(other.points - score(busy, config).points).toBe(2);
  });

  it.each([
    ['goal', { goal: { ...configV1.goal, DEF: 9 } }],
    ['assist', { assist: 4 }],
    ['clean_sheet', { clean_sheet: { ...configV1.clean_sheet, DEF: 5 } }],
    ['defensive_actions', { defensive_actions: { points: 3, threshold: { DEF: 10 } } }],
    ['rating', { rating_bonus: [[7.5, 2]] as [number, number][] }],
    ['yellow', { yellow: -2 }],
    ['appearance', { appearance: { any: 1, full: 3, full_minutes: 60 } }],
  ] as const)('a change to %s changes that line only', (key, change) => {
    const before = score(busy).breakdown;
    const after = score(busy, { ...configV1, ...change } as ScoringConfig).breakdown;
    const changed = after.filter((line, i) => line.points !== before[i]?.points);
    expect(changed.map((line) => line.key)).toEqual([key]);
  });
});

describe('for 20,000 random matches', () => {
  // A fixed seed, so a failure can be repeated.
  function* matches() {
    let seed = 20270809;
    const next = (max: number) => {
      seed = (Math.imul(seed, 1103515245) + 12345) >>> 0;
      return Math.floor(((seed >>> 8) / 2 ** 24) * (max + 1));
    };
    const codes = [...launchLeagues.values()];
    for (let i = 0; i < 20_000; i++) {
      const match = stats({
        position: positions[next(3)] ?? 'MID',
        minutes: next(95),
        goals: next(4),
        assists: next(3),
        ownGoals: next(1),
        penaltiesMissed: next(1),
        penaltiesSaved: next(1),
        yellowCards: next(1),
        redCards: next(1),
        concededOnPitch: next(6),
        saves: next(12),
        defensiveActions: next(20),
        rating: next(5) === 0 ? null : (40 + next(60)) / 10,
      });
      const elo = { own: 1200 + next(900), opponent: 1200 + next(900) };
      yield { match, elo, league: codes[next(codes.length - 1)] ?? neutral };
    }
  }

  it('lines add up, multipliers stay in range and points have one decimal', () => {
    for (const { match, elo, league: factors } of matches()) {
      const { points, base, breakdown } = scoreFixture(match, factors, elo, configV1);
      const sum = breakdown.reduce((total, line) => total + line.points, 0);
      if (roundHalfUp(sum, 1) !== points) expect.fail(JSON.stringify({ match, elo, breakdown }));
      if (roundHalfUp(points, 1) !== points || !Number.isInteger(base)) expect.fail(`${points}`);
      if (breakdown.some(({ mult }) => mult < 0.8 || mult > 1.35)) expect.fail('multiplier');
      if (match.minutes === 0 && (points !== 0 || breakdown.length > 0)) expect.fail('minutes');
    }
  });

  it('one more goal or assist never scores less', () => {
    for (const { match, elo, league: factors } of matches()) {
      if (match.minutes === 0) continue;
      const points = (changes: Partial<PlayerStats>) =>
        scoreFixture({ ...match, ...changes }, factors, elo, configV1).points;
      const now = points({});
      if (points({ goals: match.goals + 1 }) <= now) expect.fail(JSON.stringify(match));
      if (points({ assists: match.assists + 1 }) <= now) expect.fail(JSON.stringify(match));
    }
  });

  it('the same input gives the same result and is not changed', () => {
    const [first] = matches();
    if (first === undefined) return;
    const copy = structuredClone(first);
    const run = () => scoreFixture(first.match, first.league, first.elo, configV1);
    expect(run()).toEqual(run());
    expect(first).toEqual(copy);
  });
});
