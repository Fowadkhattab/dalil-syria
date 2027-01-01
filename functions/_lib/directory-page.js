const SUPABASE_URL = 'https://ujbvznbjkoisuuedaqhb.supabase.co';
const SUPABASE_KEY = 'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6InVqYnZ6bmJqa29pc3V1ZWRhcWhiIiwicm9sZSI6ImFub24iLCJpYXQiOjE3OTU5NzIzNjIsImV4cCI6MjExMTU0ODM2Mn0.tw-EA512_sAmrPL4-eFuZCVOSm81Y82__Y68kxItK2c';
const SITE = 'https://dalil-syria.pages.dev';

function esc(value = '') {
  return String(value).replace(/[&<>"']/g, (char) => ({
    '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;'
  })[char]);
}
function plain(value = '') {
  return String(value).replace(/<[^>]*>/g, ' ').replace(/\s+/g, ' ').trim().slice(0, 160);
}

export async function renderDirectoryLanding(kind, value) {
  const isCategory = kind === 'category';
  const field = isCategory ? 'category' : 'governorate';
  const route = isCategory ? 'category' : 'governorate';
  const label = isCategory ? 'محلات وخدمات ضمن قسم' : 'محلات وخدمات في';
  const query = new URLSearchParams({
    select: 'id,name,category,governorate,area,description,image_urls,phone',
    status: 'eq.active',
    [field]: `eq.${value}`,
    order: 'created_at.desc',
    limit: '100'
  });
  const response = await fetch(`${SUPABASE_URL}/rest/v1/listings?${query}`, {
    headers: { apikey: SUPABASE_KEY, Authorization: `Bearer ${SUPABASE_KEY}` }
  });
  if (!response.ok) return new Response('تعذر تحميل الدليل حالياً.', { status: 503 });
  const rows = await response.json();
  if (!rows.length) return new Response('لا توجد إعلانات نشطة في هذا القسم حالياً.', {
    status: 404, headers: { 'content-type': 'text/plain; charset=utf-8' }
  });

  const title = `${label} ${value} | دليل سوريا`;
  const description = plain(`تصفح ${rows.length} من المحلات والخدمات في ${value} ضمن دليل سوريا. اكتشف معلومات التواصل والعناوين والإعلانات النشطة.`);
  const canonical = `${SITE}/${route}/${encodeURIComponent(value)}`;
  const listItems = rows.map((item, index) => ({
    '@type': 'ListItem',
    position: index + 1,
    name: item.name,
    url: `${SITE}/listing/${encodeURIComponent(item.id)}`
  }));
  const schema = {
    '@context': 'https://schema.org',
    '@type': 'CollectionPage',
    name: title,
    description,
    url: canonical,
    mainEntity: { '@type': 'ItemList', itemListElement: listItems }
  };
  const cards = rows.map((item) => `<article style="border:1px solid #dce9df;border-radius:12px;padding:14px;margin:12px 0;background:#fff">
<h2 style="margin:0 0 6px;font-size:18px"><a style="color:#146b43" href="${SITE}/listing/${encodeURIComponent(item.id)}">${esc(item.name)}</a></h2>
<p style="margin:4px 0;color:#526258">${esc([item.category, item.governorate, item.area].filter(Boolean).join(' — '))}</p>
<p style="margin:4px 0">${esc(plain(item.description || 'تفاصيل الإعلان ومعلومات التواصل في صفحة المحل.'))}</p>
<a href="${SITE}/listing/${encodeURIComponent(item.id)}" style="color:#146b43;font-weight:bold">عرض التفاصيل</a>
</article>`).join('');
  const html = `<!doctype html><html lang="ar" dir="rtl"><head>
<meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
<meta name="robots" content="index,follow"><meta name="description" content="${esc(description)}">
<title>${esc(title)}</title><link rel="canonical" href="${canonical}">
<meta property="og:type" content="website"><meta property="og:locale" content="ar_SY">
<meta property="og:title" content="${esc(title)}"><meta property="og:description" content="${esc(description)}"><meta property="og:url" content="${canonical}">
<script type="application/ld+json">${JSON.stringify(schema).replace(/</g, '\\u003c')}</script>
</head><body style="font-family:Tahoma,Arial,sans-serif;max-width:850px;margin:30px auto;padding:0 16px;line-height:1.8;background:#f6f8f5;color:#17231d">
<header><a href="${SITE}/" style="color:#146b43;font-weight:bold;text-decoration:none">دليل سوريا</a></header>
<main><h1>${esc(title)}</h1><p>${esc(description)}</p><section>${cards}</section>
<p><a href="${SITE}/" style="color:#146b43;font-weight:bold">العودة إلى دليل سوريا وتصفح جميع الإعلانات</a></p></main>
</body></html>`;
  return new Response(html, { headers: { 'content-type': 'text/html; charset=utf-8', 'cache-control': 'public, max-age=300, s-maxage=900' } });
}
