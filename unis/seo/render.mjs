import { INFO } from './content.mjs';
import { UUID, esc, headTags, imageUrl, money, rpc, truncate, SITE_NAME } from './lib.mjs';

const CONDITION = {
  new: 'https://schema.org/NewCondition',
  like_new: 'https://schema.org/UsedCondition',
  used: 'https://schema.org/UsedCondition',
  for_parts: 'https://schema.org/DamagedCondition',
};
const CONDITION_LABEL = { new: 'New', like_new: 'Like new', used: 'Used', for_parts: 'For parts' };

function page(cfg, fields, body, status = 200) {
  return { status, head: headTags(cfg, fields), body: `<div id="seo" class="seo-snapshot">\n${body}\n</div>` };
}

function breadcrumb(cfg, trail) {
  return {
    '@context': 'https://schema.org',
    '@type': 'BreadcrumbList',
    itemListElement: trail.map(([name, path], i) => ({
      '@type': 'ListItem',
      position: i + 1,
      name,
      item: `${cfg.origin}${path}`,
    })),
  };
}

function nav(cfg, categories = []) {
  const cats = categories.map((c) => `<li><a href="/c/${esc(c.slug)}">${esc(c.name)}</a></li>`).join('');
  return `<nav aria-label="Main"><a href="/">Home</a> <a href="/browse">Browse</a> <a href="/sellers">Sellers</a> <a href="/about">How it works</a> <a href="/help">Help</a>${cats ? `<ul>${cats}</ul>` : ''}</nav>`;
}

function listingItems(cfg, items) {
  return `<ul>${items
    .map((l) => {
      const img = imageUrl(cfg, 'listings', (l.image_paths || [])[0]);
      return `<li><a href="/l/${esc(l.id)}">${img ? `<img src="${esc(img)}" alt="${esc(l.title)}" width="160" height="160" loading="lazy">` : ''}<h3>${esc(l.title)}</h3></a><p>${esc(money(l.price, l.currency))}${l.category ? ` in ${esc(l.category)}` : ''}</p></li>`;
    })
    .join('')}</ul>`;
}

function itemListLd(cfg, name, items) {
  return {
    '@context': 'https://schema.org',
    '@type': 'ItemList',
    name,
    itemListElement: items.map((l, i) => ({ '@type': 'ListItem', position: i + 1, url: `${cfg.origin}/l/${l.id}`, name: l.title })),
  };
}

function notFound(cfg, path, what) {
  return page(
    cfg,
    { title: `${what} not available | ${SITE_NAME}`, description: `This ${what.toLowerCase()} is not available. Browse other listings on UNI-SHOP.`, path, noindex: true },
    `${nav(cfg)}<h1>${esc(what)} not available</h1><p>It may have been sold, removed or the seller is not active right now.</p>`,
    404,
  );
}

export async function renderListing(cfg, id) {
  if (!UUID.test(id)) return notFound(cfg, `/l/${id}`, 'Listing');
  const d = await rpc(cfg, 'seo_listing', { p_id: id });
  if (!d) return notFound(cfg, `/l/${id}`, 'Listing');

  const path = `/l/${d.id}`;
  const price = money(d.price, d.currency);
  const where = [d.campus, d.college].filter(Boolean).join(', ');
  const kind = d.type === 'service' ? 'Service' : 'Product';
  const images = (d.image_paths || []).map((p) => imageUrl(cfg, 'listings', p)).filter(Boolean);
  const description = truncate(
    `${kind}: ${d.title}. ${price}${d.negotiable ? ' (negotiable)' : ''}.${where ? ` At ${where}.` : ''} ${d.description || ''}`,
    300,
  );

  const offer = {
    '@type': 'Offer',
    url: `${cfg.origin}${path}`,
    priceCurrency: d.currency || 'MWK',
    availability: 'https://schema.org/InStock',
    seller: { '@type': 'Person', name: d.seller?.name || 'Seller' },
  };
  if (d.price !== null && d.price !== undefined) offer.price = String(d.price);

  const product = {
    '@context': 'https://schema.org',
    '@type': d.type === 'service' ? 'Service' : 'Product',
    name: d.title,
    description: truncate(d.description || d.title, 500),
    url: `${cfg.origin}${path}`,
    offers: offer,
  };
  if (images.length) product.image = images;
  if (d.category) product.category = d.category;
  if (d.type !== 'service' && d.condition && CONDITION[d.condition]) offer.itemCondition = CONDITION[d.condition];
  if (d.type !== 'service') product.sku = d.id;

  const trail = [['Home', '/']];
  if (d.category && d.category_slug) trail.push([d.category, `/c/${d.category_slug}`]);
  trail.push([d.title, path]);

  const facts = [
    ['Price', price + (d.negotiable ? ' (negotiable)' : '')],
    d.category ? ['Category', d.category] : null,
    d.type !== 'service' && d.condition ? ['Condition', CONDITION_LABEL[d.condition] || d.condition] : null,
    d.type !== 'service' && d.quantity ? ['Available', String(d.quantity)] : null,
    where ? ['Campus', where] : null,
    d.location_label ? ['Meeting place', d.location_label] : null,
    d.seller?.name ? ['Seller', d.seller.name + (d.seller.verified ? ' (verified)' : '')] : null,
  ].filter(Boolean);

  const body = `${nav(cfg)}
<article>
<h1>${esc(d.title)}</h1>
<p>${esc(price)}</p>
${images.map((u) => `<img src="${esc(u)}" alt="${esc(d.title)}" width="640" height="640" loading="lazy">`).join('')}
${d.description ? `<p>${esc(d.description)}</p>` : ''}
<dl>${facts.map(([k, v]) => `<dt>${esc(k)}</dt><dd>${esc(v)}</dd>`).join('')}</dl>
${d.seller?.id ? `<p><a href="/p/${esc(d.seller.id)}">View seller ${esc(d.seller.name || '')}</a></p>` : ''}
${d.category && d.category_slug ? `<p><a href="/c/${esc(d.category_slug)}">More in ${esc(d.category)}</a></p>` : ''}
</article>`;

  return page(
    cfg,
    {
      title: `${truncate(d.title, 60)} | ${price} | ${SITE_NAME}`,
      description,
      path,
      image: images[0],
      type: 'product',
      ld: [product, breadcrumb(cfg, trail)],
    },
    body,
  );
}

export async function renderProfile(cfg, id) {
  if (!UUID.test(id)) return notFound(cfg, `/p/${id}`, 'Seller');
  const p = await rpc(cfg, 'seo_profile', { p_user: id });
  if (!p) return notFound(cfg, `/p/${id}`, 'Seller');
  const items = await rpc(cfg, 'seo_listings', { p_owner: id, p_limit: 48, p_offset: 0 });
  const path = `/p/${p.id}`;
  const avatar = imageUrl(cfg, 'avatars', p.avatar_path);
  const description = truncate(
    `${p.name}${p.verified ? ' (verified seller)' : ''} on UNI-SHOP${p.college ? `, ${p.college}` : ''}. ${p.listing_count} active ${p.listing_count === 1 ? 'listing' : 'listings'}. ${p.bio || ''}`,
    300,
  );
  const person = { '@context': 'https://schema.org', '@type': 'ProfilePage', mainEntity: { '@type': 'Person', name: p.name, url: `${cfg.origin}${path}` } };
  if (avatar) person.mainEntity.image = avatar;
  if (p.bio) person.mainEntity.description = truncate(p.bio, 300);
  const body = `${nav(cfg)}
<section>
<h1>${esc(p.name)}</h1>
${p.verified ? '<p>Verified seller</p>' : ''}
${p.college ? `<p>${esc(p.college)}</p>` : ''}
${p.bio ? `<p>${esc(p.bio)}</p>` : ''}
<h2>Listings</h2>
${listingItems(cfg, items || [])}
</section>`;
  return page(
    cfg,
    {
      title: `${truncate(p.name, 50)} on ${SITE_NAME}`,
      description,
      path,
      image: avatar,
      type: 'profile',
      ld: [person, breadcrumb(cfg, [['Home', '/'], [p.name, path]]), ...(items && items.length ? [itemListLd(cfg, `Listings by ${p.name}`, items)] : [])],
    },
    body,
  );
}

export async function renderHome(cfg, browse = false) {
  const [cats, items] = await Promise.all([
    rpc(cfg, 'seo_categories'),
    rpc(cfg, 'seo_listings', { p_limit: browse ? 60 : 30, p_offset: 0 }),
  ]);
  const path = browse ? '/browse' : '/';
  const title = browse ? 'Browse products and services | UNI-SHOP' : 'UNI-SHOP | Student marketplace for Malawi';
  const description = browse
    ? 'Browse the newest products and services posted by students at Malawian colleges and universities.'
    : 'Buy and sell products and services with students at your campus. UNI-SHOP is the student marketplace for Malawian colleges and universities.';
  const ld = [
    { '@context': 'https://schema.org', '@type': 'WebSite', name: SITE_NAME, url: cfg.origin, description },
    { '@context': 'https://schema.org', '@type': 'Organization', name: SITE_NAME, url: cfg.origin, logo: `${cfg.origin}/icons/Icon-512.png`, parentOrganization: { '@type': 'Organization', name: 'MTech Systems' } },
  ];
  if (items && items.length) ld.push(itemListLd(cfg, browse ? 'Latest listings' : 'New on UNI-SHOP', items));
  const body = `${nav(cfg, cats || [])}
<h1>${browse ? 'Browse products and services' : 'UNI-SHOP, the student marketplace for Malawi'}</h1>
<p>${esc(description)}</p>
<h2>Latest listings</h2>
${listingItems(cfg, items || [])}`;
  return page(cfg, { title, description, path, ld }, body);
}

export async function renderCategory(cfg, slug) {
  const cats = (await rpc(cfg, 'seo_categories')) || [];
  const cat = cats.find((c) => c.slug === slug);
  if (!cat) return notFound(cfg, `/c/${slug}`, 'Category');
  const items = await rpc(cfg, 'seo_listings', { p_category: cat.id, p_limit: 60, p_offset: 0 });
  const path = `/c/${cat.slug}`;
  const description = truncate(`Buy and sell ${cat.name} on UNI-SHOP. ${cat.listing_count} active ${cat.listing_count === 1 ? 'listing' : 'listings'} from students at Malawian colleges and universities.`, 300);
  const body = `${nav(cfg, cats)}
<h1>${esc(cat.name)}</h1>
<p>${esc(description)}</p>
${listingItems(cfg, items || [])}`;
  return page(
    cfg,
    {
      title: `${cat.name} for sale | ${SITE_NAME}`,
      description,
      path,
      ld: [breadcrumb(cfg, [['Home', '/'], [cat.name, path]]), ...(items && items.length ? [itemListLd(cfg, cat.name, items)] : [])],
    },
    body,
  );
}

export function renderInfo(cfg, kind) {
  const info = INFO[kind];
  if (!info) return null;
  const ld = [breadcrumb(cfg, [['Home', '/'], [info.h1, info.path]])];
  if (info.faq) {
    ld.push({
      '@context': 'https://schema.org',
      '@type': 'FAQPage',
      mainEntity: info.blocks.map(([q, a]) => ({ '@type': 'Question', name: q, acceptedAnswer: { '@type': 'Answer', text: a } })),
    });
  }
  const body = `${nav(cfg)}
<h1>${esc(info.h1)}</h1>
<p>${esc(info.description)}</p>
${info.blocks.map(([h, t]) => `<section><h2>${esc(h)}</h2><p>${esc(t)}</p></section>`).join('\n')}`;
  return page(cfg, { title: info.title, description: info.description, path: info.path, ld }, body);
}
