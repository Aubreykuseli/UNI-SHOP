import { esc, rpc } from './lib.mjs';
import { INFO } from './content.mjs';

export const CHUNK = 5000;

const head = '<?xml version="1.0" encoding="UTF-8"?>\n';

function iso(value) {
  const d = value ? new Date(value) : null;
  return d && !Number.isNaN(d.getTime()) ? d.toISOString() : null;
}

export async function renderSitemapIndex(cfg) {
  let counts = { listings: 0, profiles: 0 };
  try {
    counts = (await rpc(cfg, 'seo_counts')) || counts;
  } catch (e) {
    // Without the database the index still lists the pages file.
  }
  const urls = [`${cfg.origin}/sitemaps/pages.xml`];
  for (let i = 1; i <= Math.ceil((counts.listings || 0) / CHUNK); i++) urls.push(`${cfg.origin}/sitemaps/listings-${i}.xml`);
  for (let i = 1; i <= Math.ceil((counts.profiles || 0) / CHUNK); i++) urls.push(`${cfg.origin}/sitemaps/profiles-${i}.xml`);
  return `${head}<sitemapindex xmlns="http://www.sitemaps.org/schemas/sitemap/0.9">\n${urls.map((u) => `  <sitemap><loc>${esc(u)}</loc></sitemap>`).join('\n')}\n</sitemapindex>\n`;
}

function urlset(entries) {
  const rows = entries.map((e) => {
    const parts = [`<loc>${esc(e.loc)}</loc>`];
    if (e.lastmod) parts.push(`<lastmod>${e.lastmod}</lastmod>`);
    if (e.changefreq) parts.push(`<changefreq>${e.changefreq}</changefreq>`);
    if (e.priority) parts.push(`<priority>${e.priority}</priority>`);
    return `  <url>${parts.join('')}</url>`;
  });
  return `${head}<urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9">\n${rows.join('\n')}\n</urlset>\n`;
}

/** [name] is the file name, for example pages.xml or listings-2.xml. Returns null for an unknown name. */
export async function renderSitemap(cfg, name) {
  const m = /^(pages|listings-(\d+)|profiles-(\d+))\.xml$/.exec(name || '');
  if (!m) return null;

  if (m[1] === 'pages') {
    const entries = [
      { loc: `${cfg.origin}/`, changefreq: 'daily', priority: '1.0' },
      { loc: `${cfg.origin}/browse`, changefreq: 'hourly', priority: '0.9' },
      ...Object.values(INFO).map((i) => ({ loc: `${cfg.origin}${i.path}`, changefreq: 'monthly', priority: '0.3' })),
    ];
    try {
      const cats = (await rpc(cfg, 'seo_categories')) || [];
      for (const c of cats) entries.push({ loc: `${cfg.origin}/c/${c.slug}`, changefreq: 'daily', priority: '0.8' });
    } catch (e) {
      // Pages without categories are still valid.
    }
    return urlset(entries);
  }

  const index = Number(m[2] || m[3]);
  if (!Number.isInteger(index) || index < 1 || index > 200) return null;
  const isListing = Boolean(m[2]);
  const rows = (await rpc(cfg, isListing ? 'seo_sitemap_listings' : 'seo_sitemap_profiles', { p_offset: (index - 1) * CHUNK, p_limit: CHUNK })) || [];
  return urlset(
    rows.map((r) => ({
      loc: `${cfg.origin}/${isListing ? 'l' : 'p'}/${r.id}`,
      lastmod: iso(r.lastmod),
      changefreq: isListing ? 'weekly' : 'weekly',
      priority: isListing ? '0.7' : '0.5',
    })),
  );
}
