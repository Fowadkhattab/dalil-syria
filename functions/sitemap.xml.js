const SUPABASE_URL = 'https://ujbvznbjkoisuuedaqhb.supabase.co';
const SUPABASE_KEY = 'sb_publishable_xXWIfoszaaXF2l88t6Yihg_T7zW3Lm';
const SITE = 'https://dalil-syria.pages.dev';

export async function onRequestGet() {
  const urls = new Set([`${SITE}/`]);
  try {
    let offset = 0;
    const pageSize = 1000;
    while (true) {
      const response = await fetch(
        `${SUPABASE_URL}/rest/v1/listings?select=id,category,governorate&status=eq.active&order=created_at.desc&limit=${pageSize}&offset=${offset}`,
        { headers: { apikey: SUPABASE_KEY, Authorization: `Bearer ${SUPABASE_KEY}` } }
      );
      if (!response.ok) throw new Error('Supabase sitemap query failed');
      const rows = await response.json();
      for (const row of rows) {
        if (row.id) urls.add(`${SITE}/listing/${encodeURIComponent(row.id)}`);
        if (row.category) urls.add(`${SITE}/category/${encodeURIComponent(row.category)}`);
        if (row.governorate) urls.add(`${SITE}/governorate/${encodeURIComponent(row.governorate)}`);
      }
      if (rows.length < pageSize || offset >= 20000) break;
      offset += pageSize;
    }
  } catch (error) {
    // Preserve known URLs collected before a temporary API failure.
  }
  const xml = `<?xml version="1.0" encoding="UTF-8"?>
<urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9">
${[...urls].map((url) => `  <url><loc>${url}</loc></url>`).join('\n')}
</urlset>`;
  return new Response(xml, {
    headers: {
      'content-type': 'application/xml; charset=utf-8',
      'cache-control': 'public, max-age=300, s-maxage=1800'
    }
  });
}
