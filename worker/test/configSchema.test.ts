import { describe, expect, it } from 'vitest';
import { configV1 } from '../../packages/engine/test/gameDesign.ts';
import { parseScoringConfig } from '../src/scoring/configSchema.ts';

describe('parseScoringConfig', () => {
  it('accepts the config in docs/02 2.6', () => {
    expect(parseScoringConfig(configV1, 1)).toMatchObject({ version: 1, assist: 3 });
  });

  it.each([
    ['an empty config', {}],
    ['a missing position', { ...configV1, goal: { GK: 10, DEF: 6, MID: 5 } }],
    ['a card that gives points', { ...configV1, yellow: 1 }],
    ['ratings in the wrong order', { ...configV1, rating_bonus: [[7.5, 1], [8.5, 3]] }], // prettier-ignore
    ['an unknown disabled line', { ...configV1, disabled_metrics: { COL1: ['tackles'] } }],
    ['division by zero', { ...configV1, saves_per_point: 0 }],
  ])('rejects %s', (_, config) => {
    expect(() => parseScoringConfig(config, 1)).toThrow('Scoring config 1 is not valid');
  });

  it('rejects a config stored under another version', () => {
    expect(() => parseScoringConfig(configV1, 2)).toThrow('says it is version 1');
  });
});
