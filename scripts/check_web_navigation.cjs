const fs = require('node:fs');
const assert = require('node:assert/strict');
const { adaptBootstrap } = require('./prepare_web_loader.cjs');

const source = file => fs.readFileSync(file, 'utf8').replaceAll('\r', '');
const history = source('lib/core/navigation/web_in_app_history_web.dart');
const nav = source('lib/core/navigation/post_auth_navigation.dart');
const shell = source('lib/screens/post_auth_shell.dart');
const guard = source('lib/core/navigation/programmatic_pop_guard.dart');
const dashboard = source('lib/screens/user_dashboard.ui.dart');
const fixture = 'const canUse = () => typeof Intl.v8BreakIterator<"u"&&typeof Intl.Segmenter<"u";_flutter.loader.load({});';
const adapted = adaptBootstrap(fixture);
assert.ok(!adapted.includes('Intl.v8BreakIterator'));
assert.ok(adapted.includes('Intl.Segmenter'));
assert.ok(adapted.includes('canvasKitVariant:"full"'));
assert.equal(adaptBootstrap(adapted), adapted);
assert.equal(adaptBootstrap('modern'), 'modern');
assert.throws(() => adaptBootstrap('Intl.v8BreakIterator'));
assert.equal(history.match(/history\.pushState\(/g)?.length, 1);
assert.match(history, /void webInAppHistoryPushEntry\(\) \{[^}]*history\.pushState/);
assert.ok(history.includes('_programmaticBackTarget == i'));
assert.ok(guard.includes('static bool get isActive'));
assert.ok(!guard.includes('swallowsBrowserBack'));
assert.match(nav, /await StartRouterController\.refreshInPlaceIfRegistered\(\)[\s\S]*nav\.popUntil/);
for (const step of ['checkingLoading', 'deviceRegistering']) {
  const branch = shell.split('case PostAuthShellStep.' + step + ':')[1].split('case PostAuthShellStep.')[0];
  assert.ok(!branch.includes('return widget.child'));
  assert.ok(branch.includes('CartRowSkeletonList'));
}
assert.ok(!dashboard.includes('_ReturnBreathLine'));
assert.match(dashboard, /void _markDashboardFeedDirty\(\)[^}]*_requestQuietPaint\(\)/);
console.log('Web loader fixtures and navigation source checks passed.');
