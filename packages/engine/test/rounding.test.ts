import { describe, expect, it } from 'vitest';
import { clamp, roundHalfUp } from '../src/index.ts';

describe('roundHalfUp', () => {
  it.each([
    [1.005, 2, 1.01],
    [1.125, 2, 1.13],
    [10.23, 1, 10.2],
    [15.04, 1, 15],
    [-0.04, 1, 0],
    [-0.25, 1, -0.2],
  ])('rounds %d to %d decimals as %d', (value, decimals, expected) => {
    expect(roundHalfUp(value, decimals)).toBe(expected);
  });
});

describe('clamp', () => {
  it('limits both ends and leaves values inside alone', () => {
    expect([clamp(0.5, 0.9, 1.1), clamp(2, 0.9, 1.1), clamp(1, 0.9, 1.1)]).toEqual([0.9, 1.1, 1]);
  });
});
