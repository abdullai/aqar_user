// node scripts/verify_development.cjs [--flutter]
const fs = require('node:fs');
const os = require('node:os');
const path = require('node:path');
const { spawnSync } = require('node:child_process');
const assert = require('node:assert/strict');

process.chdir(path.join(__dirname, '..'));
function run(program, args) {
  const result = spawnSync(program, args, { stdio: 'inherit', windowsHide: true });
  if (result.error) throw result.error;
  if (result.status !== 0) process.exit(result.status ?? 1);
}

function flutter(args) {
  const free = Math.floor(os.freemem() / 1048576);
  if (free < 500) {
    console.error('Deferred Flutter with ' + free + ' MiB free. Record progress before resuming.');
    process.exit(2);
  }
  if (process.platform === 'win32') {
    run('cmd.exe', ['/d', '/c', 'flutter.bat', ...args]);
  } else {
    run('flutter', args);
  }
}

const tracker = fs.readFileSync('docs/PROJECT_ACCEPTANCE_AR.md', 'utf8');
const sections = [...tracker.matchAll(/^## (\d+)\. /gm)].map(m => Number(m[1]));
assert.deepEqual(sections, Array.from({ length: 32 }, (_, i) => i + 1));
const rows = [...tracker.matchAll(/^- \[([ xX])\] (\d+)\.(\d+) /gm)];
for (const section of sections) {
  const ids = rows.filter(m => Number(m[2]) === section).map(m => Number(m[3]));
  assert.ok(ids.length, 'Empty section ' + section);
  assert.deepEqual(ids, ids.map((_, i) => i + 1));
}
console.log(sections.length + ' sections, ' + rows.length + ' checklist entries.');
JSON.parse(fs.readFileSync('.vscode/settings.json', 'utf8').replace(/^\uFEFF/, ''));
run('git', ['diff', '--check', '--', 'lib', 'supabase', 'test', 'tool', 'scripts', '.vscode']);
// Run the standalone checks without booting Flutter or loading its test runner.
const vmName = process.platform === 'win32' ? 'dartvm.exe' : 'dartvm';
const vm = (process.env.PATH || '').split(path.delimiter).filter(Boolean)
  .flatMap(bin => [path.join(bin, vmName), path.join(bin, 'cache', 'dart-sdk', 'bin', vmName)])
  .find(file => path.isAbsolute(file) && fs.existsSync(file));
if (vm) {
  for (const suite of ['subscription_access', 'tax_settings']) {
    run(vm, ['--old_gen_heap_size=64', 'tool/check_' + suite + '.dart']);
  }
} else {
  console.warn('Dart VM not found on PATH. Standalone checks skipped.');
}
run(process.execPath, ['supabase/functions/subscription-renew-cron/renewal_period_test.ts']);
run(process.execPath, ['scripts/renewal_preflight_test.cjs']);
if (process.argv.includes('--flutter')) {
  flutter(['analyze', '--no-pub']);
  flutter(['test', '--no-pub', '--concurrency=1']);
} else {
  console.log('Light checks only. Flutter checks skipped.');
}
