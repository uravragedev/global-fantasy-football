// Prepares app/ on a new machine: platform folders, flavours, packages, generated code, checks.
// Safe to run again. Usage: node scripts/setup-app.mjs [--ci | --prepare]
import { spawnSync } from 'node:child_process';
import { copyFileSync, existsSync, readFileSync, rmSync, writeFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { addFlavours, addLabelPlaceholder } from './android-flavours.mjs';

const isCi = process.argv.includes('--ci');
// --prepare stops before the checks. Used by the workflow that redraws golden images.
const isPrepare = process.argv.includes('--prepare');
const app = fileURLToPath(new URL('../app/', import.meta.url));

function run(command, args) {
  console.log(`\n> ${command} ${args.join(' ')}`);
  // Flutter and Dart are .bat files on Windows, which need a shell. All arguments are fixed text.
  const result = spawnSync(command, args, {
    cwd: app,
    stdio: 'inherit',
    shell: process.platform === 'win32',
  });
  if (result.error?.code === 'ENOENT') {
    console.error(
      `${command} was not found. Install Flutter: https://docs.flutter.dev/get-started/install`,
    );
    process.exit(1);
  }
  if (result.status !== 0) process.exit(result.status ?? 1);
}

if (!existsSync(`${app}android`) || !existsSync(`${app}ios`)) {
  // `flutter create` keeps existing files but adds sample ones, which are removed again.
  const samples = ['lib/main.dart', 'test/widget_test.dart', 'README.md'].filter(
    (file) => !existsSync(app + file),
  );
  run('flutter', [
    'create',
    '--platforms=android,ios',
    '--org=com.example.appname',
    '--project-name=app',
    '.',
  ]);
  for (const file of samples) rmSync(app + file, { force: true });
}

for (const [file, edit] of [
  ['android/app/build.gradle.kts', addFlavours],
  ['android/app/src/main/AndroidManifest.xml', addLabelPlaceholder],
]) {
  writeFileSync(app + file, edit(readFileSync(app + file, 'utf8')));
}

for (const name of ['staging', 'production']) {
  const target = `${app}env/${name}.json`;
  if (!isCi && !existsSync(target)) copyFileSync(`${app}env/${name}.example.json`, target);
}

run('flutter', ['pub', 'get']);
run('dart', ['run', 'build_runner', 'build', '--delete-conflicting-outputs']);
if (!isCi) run('dart', ['format', 'lib', 'test']);
if (isPrepare) process.exit(0);
run('flutter', ['analyze', '--fatal-infos']);
// Image tests only match on the Linux machine that made them.
run('flutter', isCi ? ['test'] : ['test', '--exclude-tags', 'golden']);
console.log('\nReady. Commit app/android, app/ios and app/pubspec.lock, then start the app with:');
console.log(
  'cd app && flutter run --flavor staging -t lib/main_staging.dart --dart-define-from-file=env/staging.json',
);
