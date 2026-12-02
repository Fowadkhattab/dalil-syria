-- دليل سوريا: إعداد نهائي آمن لواجهات Data API وتخزين صور الإعلانات
-- شغّل هذا الملف مرة واحدة من Supabase > SQL Editor.
-- لا يحذف إعلانات أو حسابات أو بيانات موجودة.
begin;

-- تأكد من وجود الجداول التي يعتمد عليها إصدار الموقع الحالي.
do $$
declare
  t text;
begin
  foreach t in array array['listings','business_profiles','admin_users','listing_reports','promotion_requests'] loop
    if to_regclass('public.' || t) is null then
      raise exception 'الجدول public.% غير موجود. أوقفنا الإعداد دون إجراء تغييرات.', t;
    end if;
  end loop;
end $$;

-- اجعل الجداول المطلوبة متاحة للـ Data API بصلاحيات محددة.
grant select on public.listings to anon, authenticated;
grant insert, update, delete on public.listings to authenticated;

grant select on public.business_profiles to anon, authenticated;
grant insert, update on public.business_profiles to authenticated;

-- يستطيع المستخدم التحقق من عضويته الإدارية لنفسه فقط.
grant select on public.admin_users to authenticated;

-- استقبال البلاغات من الزوار والمستخدمين، وقراءتها/إغلاقها للإدارة فقط عبر RLS.
grant insert on public.listing_reports to anon, authenticated;
grant select, update on public.listing_reports to authenticated;

-- صاحب الإعلان يقرأ طلباته وينشئ طلب تمييز؛ الإدارة تدير الطلبات عبر RLS.
grant select, insert, update on public.promotion_requests to authenticated;

alter table public.listings enable row level security;
alter table public.business_profiles enable row level security;
alter table public.admin_users enable row level security;
alter table public.listing_reports enable row level security;
alter table public.promotion_requests enable row level security;

-- أضف سياسات ناقصة فقط، ولا تستبدل السياسات الموجودة.
do $$
begin
  if not exists (select 1 from pg_policies where schemaname='public' and tablename='admin_users' and policyname='Users can read their own admin membership') then
    create policy "Users can read their own admin membership"
      on public.admin_users for select to authenticated
      using (user_id = auth.uid());
  end if;

  if not exists (select 1 from pg_policies where schemaname='public' and tablename='listing_reports' and policyname='Visitors can submit anonymous reports') then
    create policy "Visitors can submit anonymous reports"
      on public.listing_reports for insert to anon
      with check (reporter_user_id is null);
  end if;

  if not exists (select 1 from pg_policies where schemaname='public' and tablename='listing_reports' and policyname='Users can submit their own reports') then
    create policy "Users can submit their own reports"
      on public.listing_reports for insert to authenticated
      with check (reporter_user_id = auth.uid());
  end if;

  if not exists (select 1 from pg_policies where schemaname='public' and tablename='listing_reports' and policyname='Admins can read reports') then
    create policy "Admins can read reports"
      on public.listing_reports for select to authenticated
      using (exists (select 1 from public.admin_users a where a.user_id = auth.uid()));
  end if;

  if not exists (select 1 from pg_policies where schemaname='public' and tablename='listing_reports' and policyname='Admins can resolve reports') then
    create policy "Admins can resolve reports"
      on public.listing_reports for update to authenticated
      using (exists (select 1 from public.admin_users a where a.user_id = auth.uid()))
      with check (exists (select 1 from public.admin_users a where a.user_id = auth.uid()));
  end if;

  if not exists (select 1 from pg_policies where schemaname='public' and tablename='promotion_requests' and policyname='Owners can read their promotion requests') then
    create policy "Owners can read their promotion requests"
      on public.promotion_requests for select to authenticated
      using (owner_id = auth.uid() or exists (select 1 from public.admin_users a where a.user_id = auth.uid()));
  end if;

  if not exists (select 1 from pg_policies where schemaname='public' and tablename='promotion_requests' and policyname='Owners can request promotion') then
    create policy "Owners can request promotion"
      on public.promotion_requests for insert to authenticated
      with check (owner_id = auth.uid() and status = 'pending');
  end if;

  if not exists (select 1 from pg_policies where schemaname='public' and tablename='promotion_requests' and policyname='Admins can update promotion requests') then
    create policy "Admins can update promotion requests"
      on public.promotion_requests for update to authenticated
      using (exists (select 1 from public.admin_users a where a.user_id = auth.uid()))
      with check (exists (select 1 from public.admin_users a where a.user_id = auth.uid()));
  end if;
end $$;

-- صور الإعلانات: حاوية عامة للعرض، والرفع/التعديل/الحذف داخل مجلد صاحب الحساب فقط.
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('listing-images', 'listing-images', true, 3145728, array['image/jpeg','image/png','image/webp'])
on conflict (id) do update
set public = true,
    file_size_limit = 3145728,
    allowed_mime_types = array['image/jpeg','image/png','image/webp'];

do $$
begin
  if not exists (select 1 from pg_policies where schemaname='storage' and tablename='objects' and policyname='Owners upload listing images') then
    create policy "Owners upload listing images"
      on storage.objects for insert to authenticated
      with check (bucket_id='listing-images' and (storage.foldername(name))[1] = auth.uid()::text);
  end if;
  if not exists (select 1 from pg_policies where schemaname='storage' and tablename='objects' and policyname='Owners update listing images') then
    create policy "Owners update listing images"
      on storage.objects for update to authenticated
      using (bucket_id='listing-images' and (storage.foldername(name))[1] = auth.uid()::text)
      with check (bucket_id='listing-images' and (storage.foldername(name))[1] = auth.uid()::text);
  end if;
  if not exists (select 1 from pg_policies where schemaname='storage' and tablename='objects' and policyname='Owners delete listing images') then
    create policy "Owners delete listing images"
      on storage.objects for delete to authenticated
      using (bucket_id='listing-images' and (storage.foldername(name))[1] = auth.uid()::text);
  end if;
end $$;

-- حصر الدوال ذات الصلاحيات المرتفعة بالمستخدمين المسجلين فقط.
do $
begin
  if to_regprocedure('public.is_directory_admin()') is not null then
    execute 'alter function public.is_directory_admin() set search_path = pg_catalog, public';
    execute 'revoke all on function public.is_directory_admin() from public, anon';
    execute 'grant execute on function public.is_directory_admin() to authenticated';
  end if;
  if to_regprocedure('public.approve_promotion_request(uuid)') is not null then
    execute 'alter function public.approve_promotion_request(uuid) set search_path = pg_catalog, public';
    execute 'revoke all on function public.approve_promotion_request(uuid) from public, anon';
    execute 'grant execute on function public.approve_promotion_request(uuid) to authenticated';
  end if;
  if to_regprocedure('public.reject_promotion_request(uuid)') is not null then
    execute 'alter function public.reject_promotion_request(uuid) set search_path = pg_catalog, public';
    execute 'revoke all on function public.reject_promotion_request(uuid) from public, anon';
    execute 'grant execute on function public.reject_promotion_request(uuid) to authenticated';
  end if;
end $;

commit;

-- بعد التشغيل: في Integrations > Data API تأكد من إتاحة الجداول الخمسة أعلاه،
-- ومن إتاحة دالتي approve_promotion_request و reject_promotion_request إن كانتا موجودتين.
-- لا تفعّل أي دوال أخرى لمجرد أنها موجودة.
