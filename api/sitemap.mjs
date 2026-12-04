// Vercel function: /sitemap.xml (index) and /sitemaps/<name>.xml (pages, listings, sellers).
import { config } from '../seo/lib.mjs';
import { renderSitemap, renderSitemapIndex } from '../seo/sitemap.mjs';

export default async function handler(req, res) {
  if (req.method !== 'GET' && req.method !== 'HEAD') {
    res.statusCode = 405;
    res.setHeader('allow', 'GET, HEAD');
    return res.end();
  }
  const cfg = config(process.env, req);
  const name = req.query && req.query.name ? String(req.query.name) : '';
  try {
    const xml = name ? await renderSitemap(cfg, name) : await renderSitemapIndex(cfg);
    if (!xml) {
      res.statusCode = 404;
      return res.end('Not found');
    }
    res.statusCode = 200;
    res.setHeader('content-type', 'application/xml; charset=utf-8');
    res.setHeader('cache-control', 'public, max-age=0, s-maxage=3600, stale-while-revalidate=86400');
    return res.end(req.method === 'HEAD' ? undefined : xml);
  } catch (e) {
    res.statusCode = 503;
    res.setHeader('retry-after', '300');
    return res.end('Sitemap is not available right now');
  }
}
