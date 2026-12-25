import test from 'node:test';
import assert from 'node:assert/strict';
import { spawn } from 'node:child_process';
import { createServer } from 'node:http';
import { mkdtemp, rm, writeFile } from 'node:fs/promises';
import { tmpdir } from 'node:os';
import path from 'node:path';
import { once } from 'node:events';

import {
  createHandler,
  createWatermarkFilter,
  encodeWatermarked,
  getDuration,
  normalizeSupabaseUrl,
  sanitizeListingCode,
  validateSourceUrl,
} from './server.mjs';

const supabaseUrl = normalizeSupabaseUrl('https://example.supabase.co');

test('only public property-video objects on the configured Supabase host are accepted', () => {
  const source =
    'https://example.supabase.co/storage/v1/object/public/property-videos/listing/clip.mp4';
  assert.equal(validateSourceUrl(source, supabaseUrl).pathname.endsWith('.mp4'), true);
  assert.throws(
    () =>
      validateSourceUrl(
        'https://attacker.example/storage/v1/object/public/property-videos/a.mp4',
        supabaseUrl,
      ),
    /unsupported_source/,
  );
  assert.throws(
    () =>
      validateSourceUrl(
        'https://example.supabase.co/storage/v1/object/public/property-images/a.jpg',
        supabaseUrl,
      ),
    /unsupported_source/,
  );
});

test('rejects insecure and credential-bearing storage URLs', () => {
  assert.throws(
    () =>
      validateSourceUrl(
        'http://example.supabase.co/storage/v1/object/public/property-videos/a.mp4',
        supabaseUrl,
      ),
    /unsupported_source/,
  );
  assert.throws(
    () =>
      validateSourceUrl(
        'https://user:password@example.supabase.co/storage/v1/object/public/property-videos/a.mp4',
        supabaseUrl,
      ),
    /unsupported_source/,
  );
  assert.throws(
    () => normalizeSupabaseUrl('http://example.supabase.co'),
    /invalid_supabase_url/,
  );
});

test('listing code cannot inject filter text', () => {
  assert.equal(sanitizeListingCode('123-45;drawtext=evil'), '123-45drawtextevil');
  assert.equal(sanitizeListingCode(''), '');
});

test('watermark moves over time in both axes and uses the server-owned font', () => {
  const filter = createWatermarkFilter('/tmp/watermark.txt');
  assert.match(filter, /fontfile=\/usr\/share\/fonts\/truetype\/dejavu\/DejaVuSans\.ttf/);
  assert.match(filter, /mod\(t\*73/);
  assert.match(filter, /mod\(t\*41/);
  assert.match(filter, /textfile=\/tmp\/watermark\.txt/);
});

async function withHandler(handler, run) {
  const server = createServer(handler);
  server.listen(0, '127.0.0.1');
  await once(server, 'listening');
  const address = server.address();
  try {
    await run(`http://127.0.0.1:${address.port}`);
  } finally {
    server.close();
    await once(server, 'close');
  }
}

test('export route requires a valid bearer session before accepting media', async () => {
  const handler = createHandler({
    env: {
      SUPABASE_URL: 'https://example.supabase.co',
      SUPABASE_ANON_KEY: 'public-test-key',
    },
    fetchImpl: async () => {
      throw new Error('Auth must not be called without a bearer token');
    },
  });
  await withHandler(handler, async (baseUrl) => {
    const response = await fetch(`${baseUrl}/v1/watermark`, {
      method: 'POST',
      headers: { 'content-type': 'application/json' },
      body: JSON.stringify({
        source_url:
          'https://example.supabase.co/storage/v1/object/public/property-videos/a.mp4',
        listing_code: '1234567890',
      }),
    });
    assert.equal(response.status, 401);
    assert.deepEqual(await response.json(), {
      error: 'authentication_required',
    });
  });
});

test('export route rejects a non-allowlisted origin before authenticating', async () => {
  const handler = createHandler({
    env: {
      SUPABASE_URL: 'https://example.supabase.co',
      SUPABASE_ANON_KEY: 'public-test-key',
    },
    fetchImpl: async () => {
      throw new Error('Auth must not be called for a blocked origin');
    },
  });
  await withHandler(handler, async (baseUrl) => {
    const response = await fetch(`${baseUrl}/v1/watermark`, {
      method: 'POST',
      headers: {
        origin: 'https://attacker.example',
        'content-type': 'application/json',
      },
      body: '{}',
    });
    assert.equal(response.status, 403);
  });
});

test('FFmpeg smoke test encodes an MP4 with an animated watermark when FFmpeg is installed', async (t) => {
  try {
    await run('ffmpeg', ['-version']);
    await run('ffprobe', ['-version']);
  } catch {
    t.skip('FFmpeg binaries are unavailable in this environment');
    return;
  }

  const directory = await mkdtemp(path.join(tmpdir(), 'shorts-watermark-test-'));
  const inputPath = path.join(directory, 'input.mp4');
  const outputPath = path.join(directory, 'output.mp4');
  const textPath = path.join(directory, 'watermark.txt');
  try {
    await run('ffmpeg', [
      '-y',
      '-hide_banner',
      '-loglevel',
      'error',
      '-f',
      'lavfi',
      '-i',
      'color=c=blue:s=320x240:r=24:d=2',
      '-c:v',
      'libx264',
      '-pix_fmt',
      'yuv420p',
      inputPath,
    ]);
    await writeFile(textPath, 'Mawthuq Line | ID: 1234567890', {
      encoding: 'utf8',
    });

    assert.equal(await getDuration(inputPath), 2);
    const outputSize = await encodeWatermarked(
      inputPath,
      outputPath,
      textPath,
    );
    assert.ok(outputSize > 0);
    const probe = await run('ffprobe', [
      '-v',
      'error',
      '-show_entries',
      'stream=codec_name,codec_type',
      '-of',
      'json',
      outputPath,
    ]);
    const streams = JSON.parse(probe).streams;
    assert.ok(streams.some((stream) => stream.codec_type === 'video'));
    const frameAt = async (time) =>
      run('ffmpeg', [
        '-hide_banner',
        '-loglevel',
        'error',
        '-ss',
        String(time),
        '-i',
        outputPath,
        '-frames:v',
        '1',
        '-f',
        'image2pipe',
        '-vcodec',
        'rawvideo',
        '-pix_fmt',
        'rgb24',
        'pipe:1',
      ], { binary: true });
    const first = await frameAt(0.2);
    const later = await frameAt(1.2);
    assert.equal(first.length, later.length);
    assert.notDeepEqual(first, later);
  } finally {
    await rm(directory, { recursive: true, force: true });
  }
});

function run(command, args, { binary = false } = {}) {
  return new Promise((resolve, reject) => {
    const child = spawn(command, args, { stdio: ['ignore', 'pipe', 'ignore'] });
    const chunks = [];
    child.stdout.on('data', (chunk) => chunks.push(chunk));
    child.once('error', reject);
    child.once('close', (code) => {
      if (code !== 0) reject(new Error(`${command} failed`));
      else {
        const output = Buffer.concat(chunks);
        resolve(binary ? output : output.toString('utf8'));
      }
    });
  });
}
