const SUPABASE_URL = 'https://ujbvznbjkoisuuedaqhb.supabase.co';
const SUPABASE_KEY = 'sb_publishable_xXWIfoszaaXF2l88t6Yihg_T7zW3Lm';
const SITE = 'https://dalil-syria.pages.dev';

function esc(value = '') {
  return String(value).replace(/[&<>"']/g, (char) => ({
    '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;'
  })[char]);
}
function plain(value = '') {
  return String(value).replace(/<[^>]*>/g, ' ').replace(/\s+/g, ' ').trim().slice(0, 170);
}
function page(title, description, body, status = 200, robots = 'index,follow') {
  return new Response(`<!doctype html>
<html lang="ar" dir="rtl">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1">
<meta name="robots" content="${robots}">
<meta name="description" content="${esc(description)}">
<title>${esc(title)}</title>
<link rel="canonical" href="${SITE}/listing/${esc(globalThis.__listingId || '')}">
<meta property="og:type" content="article">
<meta property="og:locale" content="ar_SY">
<meta property="og:title" content="${esc(title)}">
<meta property="og:description" content="${esc(description)}">
<meta property="og:url" content="${SITE}/listing/${esc(globalThis.__listingId || '')}">
<meta name="twitter:card" content="summary">
<meta name="twitter:title" content="${esc(title)}">
<meta name="twitter:description" content="${esc(description)}">
</head>
<body style="font-family:Tahoma,Arial,sans-serif;max-width:760px;margin:35px auto;padding:0 18px;line-height:1.9;color:#17231d">
<header><a href="${SITE}/" style="color:#146b43;font-weight:bold;text-decoration:none">دليل سوريا</a></header>
<main>${body}</main>
<footer style="margin-top:35px;border-top:1px solid #dce9df;padding-top:15px"><a href="${SITE}/" style="color:#146b43">العودة إلى دليل سوريا</a></footer>
</body></html>`, {
    status,
    headers: { 'content-type': 'text/html; charset=utf-8', 'cache-control': 'public, max-age=300, s-maxage=900' }
  });
}

export async function onRequestGet({ params }) {
  const id = String(params.id || '');
  if (!/^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i.test(id)) {
    return new Response('Not found', { status: 404 });
  }
  try {
    const query = new URLSearchParams({
      select: 'id,name,category,governorate,area,address,phone,website_url,description,image_urls,created_at,owner_id',
      id: `eq.${id}`, status: 'eq.active', limit: '1'
    });
    const response = await fetch(`${SUPABASE_URL}/rest/v1/listings?${query}`, {
      headers: { apikey: SUPABASE_KEY, Authorization: `Bearer ${SUPABASE_KEY}` }
    });
    if (!response.ok) throw new Error('Listing lookup failed');
    const rows = await response.json();
    const item = rows[0];
    if (!item) return new Response('الإعلان غير موجود أو لم يعد منشوراً.', { status: 404, headers: { 'content-type': 'text/plain; charset=utf-8' } });

    let shopName = item.name;
    if (item.owner_id) {
      const profileQuery = new URLSearchParams({ select: 'business_name', user_id: `eq.${item.owner_id}`, limit: '1' });
      const profileResponse = await fetch(`${SUPABASE_URL}/rest/v1/business_profiles?${profileQuery}`, {
        headers: { apikey: SUPABASE_KEY, Authorization: `Bearer ${SUPABASE_KEY}` }
      });
      if (profileResponse.ok) {
        const profiles = await profileResponse.json();
        if (profiles[0]?.business_name) shopName = profiles[0].business_name;
      }
    }

    const title = `${item.name} - ${item.category || 'خدمات'} في ${item.governorate || 'سوريا'} | دليل سوريا`;
    const description = plain(item.description || `${shopName} في ${item.governorate || 'سوريا'} ضمن دليل سوريا للمحلات والخدمات.`);
    const canonical = `${SITE}/listing/${encodeURIComponent(item.id)}`;
    const image = Array.isArray(item.image_urls) && item.image_urls[0] ? item.image_urls[0] : '';
    const place = [item.governorate, item.area, item.address].filter(Boolean).join('، ');
    const schema = {
      '@context': 'https://schema.org',
      '@type': 'LocalBusiness',
      name: shopName,
      description,
      url: canonical,
      ...(image ? { image } : {}),
      ...(item.phone ? { telephone: item.phone } : {}),
      ...(item.website_url ? { sameAs: [item.website_url] } : {}),
      ...(place ? { address: { '@type': 'PostalAddress', streetAddress: [item.area, item.address].filter(Boolean).join('، '), addressLocality: item.governorate || '', addressCountry: 'SY' } } : {}),
      additionalType: item.category || 'Business'
    };
    const body = `<article>
<h1>${esc(item.name)}</h1>
<p><strong>${esc(shopName)}</strong> — ${esc(item.category || 'خدمات')} في ${esc(item.governorate || 'سوريا')}</p>
${image ? `<img src="${esc(image)}" alt="${esc(item.name)}" style="max-width:100%;height:auto;border-radius:12px">` : ''}
<p>${esc(item.description || 'معلومات المحل والخدمات متاحة عبر دليل سوريا.')}</p>
${place ? `<p><strong>العنوان:</strong> ${esc(place)}</p>` : ''}
${item.phone ? `<p><strong>الهاتف:</strong> <a href="tel:${esc(item.phone)}">${esc(item.phone)}</a></p>` : ''}
${item.website_url ? `<p><a href="${esc(item.website_url)}" rel="nofollow noopener">الموقع الإلكتروني</a></p>` : ''}
<p><a href="${SITE}/" style="display:inline-block;background:#146b43;color:white;padding:10px 16px;border-radius:9px;text-decoration:none">تصفّح دليل سوريا والمزيد من المحلات</a></p>
</article>
<script type="application/ld+json">${JSON.stringify(schema).replace(/</g, '\\u003c')}</script>`;
    const responsePage = new Response(body, { headers: { 'content-type': 'text/html; charset=utf-8' } });
    // Construct the SEO document after the listing ID is known.
    const html = `<!doctype html><html lang="ar" dir="rtl"><head>
<meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
<meta name="robots" content="index,follow"><meta name="description" content="${esc(description)}">
<title>${esc(title)}</title><link rel="canonical" href="${canonical}">
<meta property="og:type" content="article"><meta property="og:locale" content="ar_SY">
<meta property="og:title" content="${esc(title)}"><meta property="og:description" content="${esc(description)}"><meta property="og:url" content="${canonical}">
<meta property="og:image" content="${esc(image || SITE + '/hero-syria.jpg')}">
<meta name="twitter:card" content="summary_large_image"><meta name="twitter:title" content="${esc(title)}"><meta name="twitter:description" content="${esc(description)}">
<script type="application/ld+json">${JSON.stringify(schema).replace(/</g, '\\u003c')}</script>
</head><body style="font-family:Tahoma,Arial,sans-serif;max-width:760px;margin:35px auto;padding:0 18px;line-height:1.9;color:#17231d">
<header><a href="${SITE}/" style="color:#146b43;font-weight:bold;text-decoration:none">دليل سوريا</a></header><main>${body.replace(/<script type="application\/ld\+json">[\s\S]*?<\/script>/, '')}</main>
<footer style="margin-top:35px;border-top:1px solid #dce9df;padding-top:15px"><a href="${SITE}/" style="color:#146b43">العودة إلى دليل سوريا</a></footer></body></html>`;
    return new Response(html, { headers: { 'content-type': 'text/html; charset=utf-8', 'cache-control': 'public, max-age=300, s-maxage=900' } });
  } catch (error) {
    return new Response('تعذر تحميل الإعلان حالياً.', { status: 503, headers: { 'content-type': 'text/plain; charset=utf-8', 'retry-after': '300' } });
  }
}
