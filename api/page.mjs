// Vercel function: serves the app's index.html with search engine content for one address.
// vercel.json rewrites /l/:id, /p/:id, /c/:slug, /browse and the information pages to this file.
import { cacheControl, config, fetchShell, renderPage } from '../seo/lib.mjs';
import { renderCategory, renderHome, renderInfo, renderListing, renderProfile } from '../seo/render.mjs';

const BUILDERS = {
  listing: (cfg, q) => renderListing(cfg, String(q.id || '')),
  profile: (cfg, q) => renderProfile(cfg, String(q.id || '')),
  category: (cfg, q) => renderCategory(cfg, String(q.slug || '')),
  browse: (cfg) => renderHome(cfg, true),
  info: (cfg, q) => renderInfo(cfg, String(q.name || '')),
};

export default async function handler(req, res) {
  if (req.method !== 'GET' && req.method !== 'HEAD') {
    res.statusCode = 405;
    res.setHeader('allow', 'GET, HEAD');
    return res.end();
  }
  const query = req.query || {};
  const build = BUILDERS[String(query.kind || '')];
  const cfg = config(process.env, req);

  let shell;
  try {
    shell = await fetchShell(cfg);
  } catch (e) {
    // The site itself could not be read: send people to the app's home page rather than an error.
    res.statusCode = 302;
    res.setHeader('location', '/');
    return res.end();
  }

  const result = build ? await renderPage(shell, cfg, (c) => build(c, query)) : { status: 200, html: shell, seo: false };
  res.statusCode = result.status;
  res.setHeader('content-type', 'text/html; charset=utf-8');
  res.setHeader('cache-control', cacheControl(result));
  return res.end(req.method === 'HEAD' ? undefined : result.html);
}
