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
// Narrow regression checks for the two editor diagnostics reported in review.
// These do not replace the Dart analyzer. Read one source file at a time.
const lintPatterns = {
  avoid_relative_lib_imports: /^[ \t]*import\s+['"](?:\.\.\/)+lib\//gm,
  curly_braces_in_flow_control_structures:
    /^[ \t]*if \([^;{}\n]*\n(?:[^;{}\n]*\n){0,6}[^;{}\n]*\) (?:return|continue|break|throw)\b[^;\n]*;/gm,
};
let checked = 0;
const findings = [];
function checkDartSources(directory) {
  for (const entry of fs.readdirSync(directory, { withFileTypes: true })) {
    const file = path.join(directory, entry.name);
    if (entry.isDirectory()) checkDartSources(file);
    if (!entry.isFile() || !file.endsWith('.dart')) continue;
    const source = fs.readFileSync(file, 'utf8');
    checked++;
    for (const [rule, pattern] of Object.entries(lintPatterns)) {
      for (const hit of source.matchAll(pattern)) {
        const line = source.slice(0, hit.index).split('\n').length;
        findings.push(file + ':' + line + ' ' + rule);
      }
    }
  }
}
for (const directory of ['lib', 'test', 'tool']) checkDartSources(directory);
if (findings.length) throw new Error(findings.join('\n'));
console.log('Dart source pattern checks passed for ' + checked + ' files.');
JSON.parse(fs.readFileSync('.vscode/settings.json', 'utf8').replace(/^\uFEFF/, ''));
run('git', ['diff', '--check', '--', 'lib', 'supabase', 'test', 'tool', 'scripts', '.vscode']);
// Run the standalone checks without booting Flutter or loading its test runner.
const vmName = process.platform === 'win32' ? 'dartvm.exe' : 'dartvm';
const vm = (process.env.PATH || '').split(path.delimiter).filter(Boolean)
  .flatMap(bin => [path.join(bin, vmName), path.join(bin, 'cache', 'dart-sdk', 'bin', vmName)])
  .find(file => path.isAbsolute(file) && fs.existsSync(file));
if (vm) {
  for (const suite of ['subscription_access', 'tax_settings', 'otp_notice',
    'card_selection', 'promo_validity', 'development_payments', 'staff_access',
    'dashboard_loads']) {
    run(vm, ['--old_gen_heap_size=64', 'tool/check_' + suite + '.dart']);
  }
} else {
  console.warn('Dart VM not found on PATH. Standalone checks skipped.');
}
run(process.execPath, ['supabase/functions/subscription-renew-cron/renewal_period_test.ts']);
run(process.execPath, ['scripts/renewal_preflight_test.cjs']);
run(process.execPath, ['scripts/check_web_navigation.cjs']);
if (process.argv.includes('--flutter')) {
  flutter(['analyze', '--no-pub']);
  flutter(['test', '--no-pub', '--concurrency=1']);
} else {
  console.log('Light checks only. Flutter checks skipped.');
}
