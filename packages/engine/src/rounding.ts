/** Limits a value to the range [min, max]. */
export function clamp(value: number, min: number, max: number): number {
  return Math.min(max, Math.max(min, value));
}

/**
 * Rounds half up, as docs/02-game-design.md 2.4 requires. The small nudge corrects binary
 * floating point, where 1.005 is stored as 1.00499999999999989.
 */
export function roundHalfUp(value: number, decimals: number): number {
  const factor = 10 ** decimals;
  const rounded = Math.floor(value * factor + 0.5 + 1e-9) / factor;
  return rounded === 0 ? 0 : rounded; // never return -0
}
