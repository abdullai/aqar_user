import { spawn } from 'node:child_process';
import { randomUUID } from 'node:crypto';
import { createWriteStream, createReadStream } from 'node:fs';
import { mkdtemp, rm, stat, writeFile } from 'node:fs/promises';
import { createServer } from 'node:http';
import { tmpdir } from 'node:os';
import path from 'node:path';
import { pipeline } from 'node:stream/promises';
import { Transform } from 'node:stream';
import { fileURLToPath } from 'node:url';

const MAX_REQUEST_BYTES = 8 * 1024;
const MAX_VIDEO_BYTES = 64 * 1024 * 1024;
const MAX_VIDEO_SECONDS = 120;
const MAX_EXPORTS_PER_MINUTE = 3;
const MAX_REDIRECTS = 2;
const JOB_TIMEOUT_MS = 180_000;
const RATE_WINDOW_MS = 60_000;
const UUID_PATTERN =
  /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;

export function normalizeSupabaseUrl(value) {
  const url = new URL(value);
  if (url.protocol !== 'https:' || url.username || url.password) {
    throw new Error('invalid_supabase_url');
  }
  return url;
}

export function validateSourceUrl(raw, supabaseUrl) {
  let url;
  try {
    url = new URL(raw);
  } catch {
    throw new Error('invalid_source_url');
  }
  if (
    url.protocol !== 'https:' ||
    url.username ||
    url.password ||
    url.port ||
    url.hostname.toLowerCase() !== supabaseUrl.hostname.toLowerCase()
  ) {
    throw new Error('unsupported_source');
  }
  if (
    !/^\/storage\/v1\/object\/public\/property-videos\/[^/].*/.test(
      url.pathname,
    )
  ) {
    throw new Error('unsupported_source');
  }
  return url;
}

export function sanitizeListingCode(value) {
  return String(value ?? '').replace(/[^A-Za-z0-9_-]/g, '').slice(0, 32);
}

export function createWatermarkFilter(textFile) {
  return [
    'drawtext',
    'fontfile=/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf',
    `textfile=${textFile}`,
    'fontcolor=white@0.82',
    'fontsize=h/22',
    'box=1',
    'boxcolor=black@0.42',
    'boxborderw=10',
    "x='mod(t*73\\,max(w-text_w\\,1))'",
    "y='mod(t*41\\,max(h-text_h\\,1))'",
  ].join(':');
}

function json(res, status, body, origin) {
  const headers = {
    'content-type': 'application/json; charset=utf-8',
    'cache-control': 'no-store',
    'x-content-type-options': 'nosniff',
  };
  if (origin) {
    headers['access-control-allow-origin'] = origin;
    headers.vary = 'Origin';
  }
  res.writeHead(status, headers);
  res.end(JSON.stringify(body));
}

function readJson(req) {
  return new Promise((resolve, reject) => {
    const chunks = [];
    let size = 0;
    req.on('data', (chunk) => {
      size += chunk.length;
      if (size > MAX_REQUEST_BYTES) {
        req.resume();
        reject(Object.assign(new Error('request_too_large'), { status: 413 }));
        return;
      }
      chunks.push(chunk);
    });
    req.on('end', () => {
      try {
        resolve(JSON.parse(Buffer.concat(chunks).toString('utf8')));
      } catch {
        reject(Object.assign(new Error('invalid_json'), { status: 400 }));
      }
    });
    req.on('error', reject);
  });
}

async function authenticate(req, config, fetchImpl) {
  const authorization = req.headers.authorization ?? '';
  if (!authorization.startsWith('Bearer ') || authorization.length > 8192) {
    return null;
  }
  const response = await fetchImpl(new URL('/auth/v1/user', config.supabaseUrl), {
    headers: {
      apikey: config.anonKey,
      authorization,
      accept: 'application/json',
    },
    signal: AbortSignal.timeout(10_000),
  });
  if (!response.ok) {
    await response.body?.cancel();
    return null;
  }
  const user = await response.json();
  return typeof user.id === 'string' && UUID_PATTERN.test(user.id)
    ? user.id.toLowerCase()
    : null;
}

let requestsSincePrune = 0;
function checkRateLimit(userId, rateLimits, now = Date.now()) {
  requestsSincePrune += 1;
  if (requestsSincePrune % 256 === 0) {
    for (const [id, times] of rateLimits) {
      if (!times.some((time) => now - time < RATE_WINDOW_MS)) {
        rateLimits.delete(id);
      }
    }
  }
  const recent = (rateLimits.get(userId) ?? []).filter(
    (time) => now - time < RATE_WINDOW_MS,
  );
  if (recent.length >= MAX_EXPORTS_PER_MINUTE) {
    rateLimits.set(userId, recent);
    return false;
  }
  recent.push(now);
  rateLimits.set(userId, recent);
  return true;
}

async function fetchSource(raw, config, fetchImpl) {
  let url = validateSourceUrl(raw, config.supabaseUrl);
  for (let redirects = 0; redirects <= MAX_REDIRECTS; redirects += 1) {
    const response = await fetchImpl(url, {
      redirect: 'manual',
      signal: AbortSignal.timeout(60_000),
    });
    if (response.status >= 300 && response.status < 400) {
      const location = response.headers.get('location');
      await response.body?.cancel();
      if (!location || redirects === MAX_REDIRECTS) {
        throw new Error('source_redirect_rejected');
      }
      url = validateSourceUrl(new URL(location, url).toString(), config.supabaseUrl);
      continue;
    }
    if (!response.ok || !response.body) {
      await response.body?.cancel();
      throw new Error('source_fetch_failed');
    }
    const contentType = (response.headers.get('content-type') ?? '').toLowerCase();
    if (
      contentType.includes('text/html') ||
      contentType.includes('javascript') ||
      contentType.includes('image/')
    ) {
      await response.body.cancel();
      throw new Error('source_not_video');
    }
    const length = Number(response.headers.get('content-length'));
    if (Number.isFinite(length) && length > MAX_VIDEO_BYTES) {
      await response.body.cancel();
      throw new Error('video_too_large');
    }
    return response;
  }
  throw new Error('source_redirect_rejected');
}

async function downloadToFile(response, filePath) {
  let bytes = 0;
  const limiter = new Transform({
    transform(chunk, _encoding, callback) {
      bytes += chunk.length;
      if (bytes > MAX_VIDEO_BYTES) {
        callback(new Error('video_too_large'));
      } else {
        callback(null, chunk);
      }
    },
  });
  await pipeline(response.body, limiter, createWriteStream(filePath, { flags: 'wx' }));
  if (bytes === 0) throw new Error('empty_video');
}

function runProcess(command, args, timeoutMs) {
  return new Promise((resolve, reject) => {
    const child = spawn(command, args, { stdio: ['ignore', 'pipe', 'ignore'] });
    const output = [];
    let outputBytes = 0;
    const timeout = setTimeout(() => child.kill('SIGKILL'), timeoutMs);
    child.stdout?.on('data', (chunk) => {
      outputBytes += chunk.length;
      if (outputBytes <= 16 * 1024) output.push(chunk);
    });
    child.once('error', (error) => {
      clearTimeout(timeout);
      reject(error);
    });
    child.once('close', (code, signal) => {
      clearTimeout(timeout);
      if (code !== 0) {
        reject(new Error(signal ? 'process_timeout' : 'process_failed'));
      } else {
        resolve(Buffer.concat(output).toString('utf8').trim());
      }
    });
  });
}

export async function getDuration(inputPath) {
  const result = await runProcess(
    'ffprobe',
    [
      '-v',
      'error',
      '-show_entries',
      'format=duration',
      '-of',
      'default=noprint_wrappers=1:nokey=1',
      inputPath,
    ],
    15_000,
  );
  const seconds = Number(result);
  if (!Number.isFinite(seconds) || seconds <= 0) {
    throw new Error('invalid_video');
  }
  if (seconds > MAX_VIDEO_SECONDS) throw new Error('video_too_long');
  return seconds;
}

export async function encodeWatermarked(inputPath, outputPath, textPath) {
  await runProcess(
    'ffmpeg',
    [
      '-y',
      '-hide_banner',
      '-loglevel',
      'error',
      '-i',
      inputPath,
      '-t',
      String(MAX_VIDEO_SECONDS),
      '-vf',
      createWatermarkFilter(textPath),
      '-map',
      '0:v:0',
      '-map',
      '0:a?',
      '-c:v',
      'libx264',
      '-preset',
      'veryfast',
      '-crf',
      '25',
      '-pix_fmt',
      'yuv420p',
      '-c:a',
      'aac',
      '-b:a',
      '128k',
      '-movflags',
      '+faststart',
      outputPath,
    ],
    JOB_TIMEOUT_MS,
  );
  const output = await stat(outputPath);
  if (output.size <= 0 || output.size > MAX_VIDEO_BYTES) {
    throw new Error('video_output_size_invalid');
  }
  return output.size;
}

export function createHandler({
  env = process.env,
  fetchImpl = fetch,
  rateLimits = new Map(),
} = {}) {
  let config;
  try {
    config = {
      supabaseUrl: normalizeSupabaseUrl(env.SUPABASE_URL),
      anonKey: String(env.SUPABASE_ANON_KEY ?? '').trim(),
      origins: new Set(
        String(
          env.ALLOWED_ORIGINS ??
            'https://eaqar-mawthuq.web.app,https://eaqar-mawthuq.firebaseapp.com',
        )
          .split(',')
          .map((origin) => origin.trim())
          .filter(Boolean),
      ),
    };
    if (!config.anonKey) throw new Error('missing_anon_key');
  } catch {
    throw new Error('service_configuration_invalid');
  }

  return async (req, res) => {
    const origin = req.headers.origin;
    if (origin && !config.origins.has(origin)) {
      json(res, 403, { error: 'origin_not_allowed' });
      return;
    }
    if (req.method === 'OPTIONS') {
      const headers = {
        'access-control-allow-methods': 'POST, OPTIONS',
        'access-control-allow-headers': 'authorization, content-type',
        'access-control-max-age': '600',
        vary: 'Origin',
      };
      if (origin) headers['access-control-allow-origin'] = origin;
      res.writeHead(204, headers);
      res.end();
      return;
    }
    if (req.method === 'GET' && req.url === '/healthz') {
      json(res, 200, { ok: true }, origin);
      return;
    }
    if (req.method !== 'POST' || req.url !== '/v1/watermark') {
      json(res, 404, { error: 'not_found' }, origin);
      return;
    }

    let userId;
    try {
      userId = await authenticate(req, config, fetchImpl);
    } catch {
      json(res, 503, { error: 'authentication_unavailable' }, origin);
      return;
    }
    if (!userId) {
      json(res, 401, { error: 'authentication_required' }, origin);
      return;
    }
    if (!checkRateLimit(userId, rateLimits)) {
      json(res, 429, { error: 'rate_limit_exceeded' }, origin);
      return;
    }

    let body;
    try {
      body = await readJson(req);
    } catch (error) {
      json(res, error.status ?? 400, { error: error.status ? 'request_too_large' : 'invalid_json' }, origin);
      return;
    }
    if (
      !body ||
      typeof body.source_url !== 'string' ||
      typeof body.listing_code !== 'string'
    ) {
      json(res, 400, { error: 'invalid_request' }, origin);
      return;
    }

    const directory = await mkdtemp(path.join(tmpdir(), 'shorts-watermark-'));
    const inputPath = path.join(directory, `${randomUUID()}.input`);
    const outputPath = path.join(directory, `${randomUUID()}.mp4`);
    const textPath = path.join(directory, `${randomUUID()}.txt`);
    let responseStarted = false;
    try {
      const source = await fetchSource(body.source_url, config, fetchImpl);
      await downloadToFile(source, inputPath);
      await getDuration(inputPath);
      const code = sanitizeListingCode(body.listing_code);
      const watermark = code
        ? `Mawthuq Line | ID: ${code}`
        : 'Mawthuq Line';
      await writeFile(textPath, watermark, { encoding: 'utf8', flag: 'wx' });
      const size = await encodeWatermarked(inputPath, outputPath, textPath);
      res.writeHead(200, {
        'content-type': 'video/mp4',
        'content-length': String(size),
        'content-disposition': 'attachment; filename="mawthuq_line.mp4"',
        'cache-control': 'no-store',
        'x-content-type-options': 'nosniff',
        ...(origin
          ? {
              'access-control-allow-origin': origin,
              vary: 'Origin',
            }
          : {}),
      });
      responseStarted = true;
      await pipeline(createReadStream(outputPath), res);
    } catch (error) {
      const code = String(error?.message ?? '');
      const expected = new Map([
        ['invalid_source_url', [400, 'invalid_source_url']],
        ['unsupported_source', [400, 'unsupported_source']],
        ['source_redirect_rejected', [400, 'source_redirect_rejected']],
        ['source_fetch_failed', [502, 'source_fetch_failed']],
        ['source_not_video', [415, 'source_not_video']],
        ['video_too_large', [413, 'video_too_large']],
        ['video_too_long', [413, 'video_too_long']],
        ['empty_video', [422, 'invalid_video']],
        ['invalid_video', [422, 'invalid_video']],
        ['process_timeout', [504, 'video_processing_timeout']],
        ['video_output_size_invalid', [413, 'video_output_size_invalid']],
      ]);
      const mapped = expected.get(code);
      if (!responseStarted && !res.headersSent) {
        json(res, mapped?.[0] ?? 500, { error: mapped?.[1] ?? 'video_processing_failed' }, origin);
      } else {
        res.destroy();
      }
      if (!mapped) console.error('Video export failed:', error?.name ?? 'Error');
    } finally {
      try {
        await rm(directory, { recursive: true, force: true });
      } catch {
        console.error('Temporary video cleanup failed');
      }
    }
  };
}

if (process.argv[1] && path.resolve(process.argv[1]) === fileURLToPath(import.meta.url)) {
  const handler = createHandler();
  const port = Number(process.env.PORT ?? 8080);
  const server = createServer(handler);
  server.requestTimeout = 30_000;
  server.headersTimeout = 10_000;
  server.listen(port, '0.0.0.0');
}
