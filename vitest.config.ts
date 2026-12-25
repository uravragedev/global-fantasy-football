import { defineConfig } from 'vitest/config';

export default defineConfig({
  test: {
    projects: [
      { test: { name: 'engine', include: ['packages/engine/test/**/*.test.ts'] } },
      { test: { name: 'worker', include: ['worker/test/**/*.test.ts'] } },
      { test: { name: 'db', include: ['supabase/tests/**/*.test.ts'], testTimeout: 60_000 } },
    ],
  },
});
