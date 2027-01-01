const SUPABASE_URL = 'https://ujbvznbjkoisuuedaqhb.supabase.co';
const SUPABASE_KEY = 'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6InVqYnZ6bmJqa29pc3V1ZWRhcWhiIiwicm9sZSI6ImFub24iLCJpYXQiOjE3OTU5NzIzNjIsImV4cCI6MjExMTU0ODM2Mn0.tw-EA512_sAmrPL4-eFuZCVOSm81Y82__Y68kxItK2c';
const SITE = 'https://dalil-syria.pages.dev';

function xmlEscape(value) {
  return String(value).replace(/[&<>"']/g, (char) => ({
    '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&apos;'
  })[char]);
}

export async function onRequestGet() {
  const urls = new Set([`${SITE}/`]);

  try {
    let offset = 0;
    const pageSize = 1000;

    while (true) {
      const query = new URLSearchParams({
        select: 'id,category,governorate',
        status: 'eq.active',
        order: 'created_at.desc',
        limit: String(pageSize),
        offset: String(offset)
      });
      const response = await fetch(`${SUPABASE_URL}/rest/v1/listings?${query}`, {
        headers: {
          apikey: SUPABASE_KEY,
          Authorization: `Bearer ${SUPABASE_KEY}`
        }
      });

      if (!response.ok) {
        return new Response('تعذر إنشاء خريطة الموقع حالياً.', {
          status: 503,
          headers: {
            'content-type': 'text/plain; charset=utf-8',
            'cache-control': 'no-store',
            'retry-after': '300'
          }
        });
      }

      const rows = await response.json();
      for (const row of rows) {
        if (row.id) urls.add(`${SITE}/listing/${encodeURIComponent(row.id)}`);
        if (row.category) urls.add(`${SITE}/category/${encodeURIComponent(row.category)}`);
        if (row.governorate) urls.add(`${SITE}/governorate/${encodeURIComponent(row.governorate)}`);
      }

      if (rows.length < pageSize) break;
      offset += pageSize;
      if (offset >= 50000) break;
    }
  } catch (error) {
    return new Response('تعذر الاتصال بمصدر بيانات خريطة الموقع حالياً.', {
      status: 503,
      headers: {
        'content-type': 'text/plain; charset=utf-8',
        'cache-control': 'no-store',
        'retry-after': '300'
      }
    });
  }

  const xml = `<?xml version="1.0" encoding="UTF-8"?>
<urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9">
${[...urls].map((url) => `  <url><loc>${xmlEscape(url)}</loc></url>`).join('\n')}
</urlset>`;

  return new Response(xml, {
    headers: {
      'content-type': 'application/xml; charset=utf-8',
      'x-content-type-options': 'nosniff',
      'cache-control': 'public, max-age=300, s-maxage=1800'
    }
  });
}
