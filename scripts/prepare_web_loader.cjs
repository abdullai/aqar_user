// Flutter's Chromium renderer in this SDK requires a legacy iterator.
// Use the full CanvasKit build when the generated JS still probes that API.
// Never edit the SDK or emulate the deprecated constructor.
const fs = require('node:fs');
const path = require('node:path');
const assert = require('node:assert/strict');
const vm = require('node:vm');

const probe = 'typeof Intl.v8BreakIterator<"u"&&typeof Intl.Segmenter<"u"';
const load = '_flutter.loader.load({});';
const full = '_flutter.loader.load({config:{canvasKitVariant:"full"}});';

function adaptBootstrap(source) {
  if (!source.includes('Intl.v8BreakIterator')) return source;
  assert.equal(source.split(probe).length, 2, 'Review updated Flutter loader probe');
  assert.ok(source.includes(load), 'Review custom Flutter loader configuration');
  const output = source.replace(probe, 'typeof Intl.Segmenter==="function"')
    .replace(load, full);
  assert.ok(!output.includes('Intl.v8BreakIterator'));
  new vm.Script(output);
  return output;
}

if (require.main === module) {
  const file = path.resolve(__dirname, '../build/web/flutter_bootstrap.js');
  const input = fs.readFileSync(file, 'utf8');
  const output = adaptBootstrap(input);
  assert.equal(adaptBootstrap(output), output);
  if (input !== output && !process.argv.includes('--check')) {
    fs.writeFileSync(file, output);
  }
  console.log(input === output ? 'No legacy bootstrap probe.' :
    process.argv.includes('--check') ? 'Bootstrap adaptation validated in memory.' :
      'Selected full CanvasKit and modern text segmentation probe.');
}

module.exports = { adaptBootstrap };
