import js from '@eslint/js';
import tseslint from 'typescript-eslint';

export default tseslint.config(
  { ignores: ['**/node_modules/**', 'app/**', 'docs/**', 'scripts/**'] },
  js.configs.recommended,
  ...tseslint.configs.strict,
);
