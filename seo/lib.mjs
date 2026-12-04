// Shared helpers for the server rendered pages. Runs on Vercel functions and in Node (tests).

export const DEFAULT_SUPABASE_URL = 'https://zoqibqadvlnckbcciosc.supabase.co';
export const DEFAULT_ORIGIN = 'https://uni-shop.app';
export const SITE_NAME = 'UNI-SHOP';
export const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;

const HOST_RE = /^[a-z0-9]([a-z0-9.-]*[a-z0-9])?(:\d{1,5})?$/i;

/**
 * The address this deployment is served from, read from the request (Vercel sets x-forwarded-host).
 * Only used when SITE_ORIGIN is not configured, so a .vercel.app deployment never reads its page
 * shell from a domain that is not attached yet. Returns '' when the request has no usable host.
 */
export function originFromRequest(req) {
  const h = (req && req.headers) || {};
  const first = (v) => String(Array.isArray(v) ? v[0] : v || '').split(',')[0].trim();
  const host = first(h['x-forwarded-host']) || first(h.host);
  if (!host || !HOST_RE.test(host)) return '';
  const proto = first(h['x-forwarded-proto']).toLowerCase();
  const local = /^(localhost|127\.0\.0\.1)(:|$)/.test(host);
  return `${proto === 'http' || (local && proto !== 'https') ? 'http' : 'https'}://${host}`;
}

/** SITE_ORIGIN wins. Without it the request's own address is used, then the production default. */
export function config(env = {}, req = null) {
  const origin = env.SITE_ORIGIN || originFromRequest(req) || DEFAULT_ORIGIN;
  return {
    supabaseUrl: (env.SUPABASE_URL || DEFAULT_SUPABASE_URL).replace(/\/+$/, ''),
    serviceKey: env.SUPABASE_SERVICE_KEY || '',
    origin: origin.replace(/\/+$/, ''),
  };
}

export function esc(value) {
  return String(value ?? '')
    .replace(/&/g, '&amp;')
    .replace(/</g, '&lt;')
    .replace(/>/g, '&gt;')
    .replace(/"/g, '&quot;')
    .replace(/'/g, '&#39;');
}

/** JSON for a <script type="application/ld+json"> block. Never lets the data close the tag. */
export function jsonLd(data) {
  return JSON.stringify(data).replace(/</g, '\\u003c').replace(/>/g, '\\u003e').replace(/&/g, '\\u0026');
}

export function truncate(text, max) {
  const t = String(text ?? '').replace(/\s+/g, ' ').trim();
  if (t.length <= max) return t;
  return t.slice(0, Math.max(0, max - 3)).replace(/\s+\S*$/, '') + '...';
}

export function money(price, currency = 'MWK') {
  if (price === null || price === undefined) return 'Price on request';
  const n = Number(price);
  if (!Number.isFinite(n)) return 'Price on request';
  const whole = Math.abs(n - Math.round(n)) < 0.005;
  const text = n.toLocaleString('en-US', { minimumFractionDigits: whole ? 0 : 2, maximumFractionDigits: 2 });
  return `${currency} ${text}`;
}

export function imageUrl(cfg, bucket, path) {
  if (!path) return null;
  const clean = String(path).split('/').map(encodeURIComponent).join('/');
  return `${cfg.supabaseUrl}/storage/v1/object/public/${bucket}/${clean}`;
}

/** Calls a database function with the service key. Returns the JSON result, or throws. */
export async function rpc(cfg, name, args = {}) {
  if (!cfg.serviceKey) throw new Error('SUPABASE_SERVICE_KEY is not set');
  const res = await fetch(`${cfg.supabaseUrl}/rest/v1/rpc/${name}`, {
    method: 'POST',
    headers: {
      'content-type': 'application/json',
      apikey: cfg.serviceKey,
      authorization: `Bearer ${cfg.serviceKey}`,
    },
    body: JSON.stringify(args),
  });
  if (!res.ok) throw new Error(`rpc ${name} failed with ${res.status}`);
  return await res.json();
}

const HEAD_RE = /<!--SEO_HEAD_START-->[\s\S]*?<!--SEO_HEAD_END-->/;
const BODY_RE = /<!--SEO_BODY_START-->[\s\S]*?<!--SEO_BODY_END-->/;

/** Puts the page specific head tags and crawlable content into the app's index.html. */
export function inject(html, page) {
  let out = html.replace(HEAD_RE, () => `<!--SEO_HEAD_START-->\n${page.head}\n  <!--SEO_HEAD_END-->`);
  out = out.replace(BODY_RE, () => `<!--SEO_BODY_START-->\n${page.body}\n  <!--SEO_BODY_END-->`);
  return out;
}

/**
 * Builds the <head> tags. [page] fields: title, description, path, image, type, noindex, ld (array of objects).
 */
export function headTags(cfg, page) {
  const url = `${cfg.origin}${page.path || '/'}`;
  const robots = page.noindex ? 'noindex, nofollow' : 'index, follow, max-image-preview:large';
  const image = page.image || `${cfg.origin}/icons/Icon-512.png`;
  const card = page.image ? 'summary_large_image' : 'summary';
  const lines = [
    `<title>${esc(page.title)}</title>`,
    `<meta name="description" content="${esc(page.description)}">`,
    `<meta name="robots" content="${robots}">`,
    `<link rel="canonical" href="${esc(url)}">`,
    `<meta property="og:type" content="${esc(page.type || 'website')}">`,
    `<meta property="og:site_name" content="${SITE_NAME}">`,
    `<meta property="og:title" content="${esc(page.title)}">`,
    `<meta property="og:description" content="${esc(page.description)}">`,
    `<meta property="og:url" content="${esc(url)}">`,
    `<meta property="og:image" content="${esc(image)}">`,
    `<meta name="twitter:card" content="${card}">`,
    `<meta name="twitter:title" content="${esc(page.title)}">`,
    `<meta name="twitter:description" content="${esc(page.description)}">`,
    `<meta name="twitter:image" content="${esc(image)}">`,
  ];
  for (const block of page.ld || []) {
    lines.push(`<script type="application/ld+json">${jsonLd(block)}</script>`);
  }
  return lines.map((l) => `  ${l}`).join('\n');
}

/** The page shell (the app's index.html) is read from the live site, cached for a minute per instance. */
let shellCache = { url: '', at: 0, html: '' };

export async function fetchShell(cfg, now = Date.now()) {
  const url = `${cfg.origin}/index.html`;
  if (shellCache.url === url && now - shellCache.at < 60_000 && shellCache.html) return shellCache.html;
  const res = await fetch(url, { headers: { accept: 'text/html' } });
  if (!res.ok) throw new Error(`shell ${res.status}`);
  const html = await res.text();
  if (!HEAD_RE.test(html)) throw new Error('shell has no SEO markers');
  shellCache = { url, at: now, html };
  return html;
}

/**
 * Builds the page for an address. [build] receives the config and returns { status, head, body } or null.
 * If anything fails the plain app shell is returned, never an error page.
 */
export async function renderPage(shell, cfg, build) {
  let page = null;
  try {
    page = await build(cfg);
  } catch (e) {
    page = null;
  }
  if (!page) return { status: 200, html: shell, seo: false };
  return { status: page.status || 200, html: inject(shell, page), seo: true };
}

/** Browsers always revalidate; Vercel's edge keeps good pages for ten minutes and serves stale ones while refreshing. */
export function cacheControl(result) {
  if (!result.seo) return 'public, max-age=0, must-revalidate';
  if (result.status === 200) return 'public, max-age=0, s-maxage=600, stale-while-revalidate=86400';
  return 'public, max-age=0, s-maxage=60';
}
