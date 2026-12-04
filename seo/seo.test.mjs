import { test } from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { cacheControl, config, esc, fetchShell, inject, jsonLd, money, renderPage } from './lib.mjs';
import { renderCategory, renderHome, renderInfo, renderListing, renderProfile } from './render.mjs';
import { renderSitemap, renderSitemapIndex } from './sitemap.mjs';

const indexHtml = readFileSync(new URL('../web/index.html', import.meta.url), 'utf8');
const cfg = config({ SUPABASE_URL: 'https://db.example.co', SUPABASE_SERVICE_KEY: 'k', SITE_ORIGIN: 'https://uni-shop.app' });
const ID = '11111111-2222-3333-4444-555555555555';

const listing = {
  id: ID, type: 'product', title: 'Dell Latitude </script><b>"laptop"', description: 'Good laptop, 8GB RAM & SSD.', price: 450000, currency: 'MWK',
  negotiable: true, condition: 'used', quantity: 1, image_paths: ['u1/a b.jpg'], category: 'Electronics', category_slug: 'electronics',
  college: 'MUST', campus: 'Thyolo', location_label: 'Library gate', seller: { id: 'aaaaaaaa-2222-3333-4444-555555555555', name: 'Chisomo', verified: true },
};
const cats = [{ id: 'c1', name: 'Electronics', slug: 'electronics', sort_order: 1, listing_count: 3 }];
const cards = [{ id: ID, title: 'Phone', price: 1000, currency: 'MWK', image_paths: ['x.jpg'], category: 'Electronics', category_slug: 'electronics' }];

function mockRpc(map) {
  globalThis.fetch = async (url, init) => {
    const name = String(url).split('/rpc/')[1];
    assert.equal(init.headers.apikey, 'k');
    const v = map[name];
    if (v instanceof Error) return new Response('boom', { status: 500 });
    return new Response(JSON.stringify(v ?? null), { status: 200, headers: { 'content-type': 'application/json' } });
  };
}

test('money formats whole and decimal prices', () => {
  assert.equal(money(450000, 'MWK'), 'MWK 450,000');
  assert.equal(money(12.5, 'MWK'), 'MWK 12.50');
  assert.equal(money(null), 'Price on request');
});

test('esc and jsonLd never let data break out', () => {
  assert.equal(esc('<a href="x">&\'</a>'), '&lt;a href=&quot;x&quot;&gt;&amp;&#39;&lt;/a&gt;');
  assert.ok(!jsonLd({ a: '</script><script>alert(1)</script>' }).includes('</script>'));
});

test('listing page has title, canonical, product data and safe html', async () => {
  mockRpc({ seo_listing: listing });
  const p = await renderListing(cfg, ID);
  assert.equal(p.status, 200);
  const html = inject(indexHtml, p);
  assert.match(html, /<title>Dell Latitude &lt;\/script&gt;/);
  assert.ok(html.includes(`<link rel="canonical" href="https://uni-shop.app/l/${ID}">`));
  assert.ok(html.includes('og:image" content="https://db.example.co/storage/v1/object/public/listings/u1/a%20b.jpg"'));
  assert.ok(!html.includes('<b>"laptop"'), 'raw title must not appear unescaped');
  assert.ok(!/<script>alert/.test(html));
  const blocks = [...html.matchAll(/<script type="application\/ld\+json">([\s\S]*?)<\/script>/g)].map((m) => JSON.parse(m[1]));
  const product = blocks.find((b) => b['@type'] === 'Product');
  assert.equal(product.offers.price, '450000');
  assert.equal(product.offers.priceCurrency, 'MWK');
  assert.equal(product.offers.itemCondition, 'https://schema.org/UsedCondition');
  assert.ok(blocks.find((b) => b['@type'] === 'BreadcrumbList'));
  assert.ok(html.includes('<h1>Dell Latitude'));
  assert.ok(!html.includes('SEO_HEAD_START-->\n  <title>UNI-SHOP | Student'), 'default head replaced');
});

test('missing or invalid listing gives 404 with noindex', async () => {
  mockRpc({ seo_listing: null });
  const a = await renderListing(cfg, ID);
  assert.equal(a.status, 404);
  assert.match(a.head, /noindex/);
  const b = await renderListing(cfg, 'not-a-uuid');
  assert.equal(b.status, 404);
});

test('service listing uses Service type without condition', async () => {
  mockRpc({ seo_listing: { ...listing, type: 'service', condition: null } });
  const p = await renderListing(cfg, ID);
  const ld = [...p.head.matchAll(/ld\+json">([\s\S]*?)<\/script>/g)].map((m) => JSON.parse(m[1]));
  assert.ok(ld.find((b) => b['@type'] === 'Service'));
});

test('home, category and profile pages render', async () => {
  mockRpc({ seo_categories: cats, seo_listings: cards, seo_profile: { id: ID, name: 'Chisomo', verified: true, bio: 'Hi', listing_count: 1, college: 'MUST' } });
  const home = await renderHome(cfg);
  assert.match(home.body, /href="\/c\/electronics"/);
  assert.match(home.body, new RegExp(`href="/l/${ID}"`));
  const cat = await renderCategory(cfg, 'electronics');
  assert.match(cat.head, /Electronics for sale/);
  assert.equal((await renderCategory(cfg, 'nope')).status, 404);
  const prof = await renderProfile(cfg, ID);
  assert.match(prof.head, /ProfilePage/);
});

test('info pages and FAQ data', () => {
  const help = renderInfo(cfg, 'help');
  assert.match(help.head, /FAQPage/);
  assert.equal(renderInfo(cfg, 'nothing'), null);
});

test('sitemaps list chunks and urls', async () => {
  mockRpc({ seo_counts: { listings: 5001, profiles: 2 }, seo_sitemap_listings: [{ id: ID, lastmod: '2026-11-01T10:00:00Z' }], seo_categories: cats });
  const idx = await renderSitemapIndex(cfg);
  assert.match(idx, /listings-2\.xml/);
  assert.match(idx, /profiles-1\.xml/);
  assert.ok(!/profiles-2\.xml/.test(idx));
  const l = await renderSitemap(cfg, 'listings-1.xml');
  assert.match(l, new RegExp(`https://uni-shop.app/l/${ID}</loc><lastmod>2026-11-01T10:00:00.000Z`));
  const pages = await renderSitemap(cfg, 'pages.xml');
  assert.match(pages, /\/c\/electronics/);
  assert.equal(await renderSitemap(cfg, '../etc.xml'), null);
  assert.equal(await renderSitemap(cfg, 'listings-0.xml'), null);
});

function cfgWith(key) {
  return config({ SUPABASE_URL: 'https://db.example.co', SUPABASE_SERVICE_KEY: key, SITE_ORIGIN: 'https://uni-shop.app' });
}

test('renderPage falls back to the plain app when the database fails', async () => {
  mockRpc({ seo_listing: new Error('x') });
  const r = await renderPage(indexHtml, cfg, (c) => renderListing(c, ID));
  assert.equal(r.status, 200);
  assert.equal(r.seo, false);
  assert.equal(r.html, indexHtml);
  assert.equal(cacheControl(r), 'public, max-age=0, must-revalidate');
});

test('renderPage keeps 404 status and noindex for a missing listing', async () => {
  mockRpc({ seo_listing: null });
  const r = await renderPage(indexHtml, cfg, (c) => renderListing(c, ID));
  assert.equal(r.status, 404);
  assert.match(r.html, /noindex/);
  assert.match(cacheControl(r), /s-maxage=60$/);
});

test('good pages are cached at the edge', async () => {
  mockRpc({ seo_listing: listing });
  const r = await renderPage(indexHtml, cfg, (c) => renderListing(c, ID));
  assert.equal(r.status, 200);
  assert.match(cacheControl(r), /s-maxage=600/);
});

test('missing service key serves the plain app', async () => {
  const r = await renderPage(indexHtml, cfgWith(''), (c) => renderListing(c, ID));
  assert.equal(r.seo, false);
  assert.equal(r.html, indexHtml);
});

test('fetchShell reads the live index.html and checks its markers', async () => {
  let calls = 0;
  globalThis.fetch = async (url) => {
    calls++;
    assert.equal(String(url), 'https://uni-shop.app/index.html');
    return new Response(indexHtml, { status: 200 });
  };
  const a = await fetchShell(cfg, 1_000_000);
  const b = await fetchShell(cfg, 1_000_500);
  assert.equal(a, indexHtml);
  assert.equal(b, indexHtml);
  assert.equal(calls, 1, 'second read comes from the cache');
  globalThis.fetch = async () => new Response('<html></html>', { status: 200 });
  await assert.rejects(() => fetchShell(cfg, 9_000_000), /markers/);
});

test('origin: SITE_ORIGIN wins, otherwise the request host, otherwise the default', async () => {
  const { originFromRequest } = await import('./lib.mjs');
  const req = { headers: { 'x-forwarded-host': 'unishop-silk.vercel.app', 'x-forwarded-proto': 'https' } };
  assert.equal(config({}, req).origin, 'https://unishop-silk.vercel.app');
  assert.equal(config({ SITE_ORIGIN: 'https://uni-shop.app/' }, req).origin, 'https://uni-shop.app');
  assert.equal(config({}, null).origin, 'https://uni-shop.app');
  assert.equal(originFromRequest({ headers: { host: 'localhost:3000', 'x-forwarded-proto': 'http' } }), 'http://localhost:3000');
  assert.equal(originFromRequest({ headers: { 'x-forwarded-host': 'evil.com/x"><script>' } }), '');
});
