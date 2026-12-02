-- دليل سوريا: إعداد نهائي آمن لواجهات Data API وتخزين صور الإعلانات
-- شغّل هذا الملف مرة واحدة من Supabase > SQL Editor.
-- لا يحذف إعلانات أو حسابات أو بيانات موجودة.
begin;

-- إتاحة مخطط public للـ Data API للأدوار التي تستخدم الموقع، مع بقاء التحكم عبر GRANT وRLS.
grant usage on schema public to anon, authenticated;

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

  if not exists (select 1 from pg_policies where schemaname='public' and tablename='promotion_requests' and policyname='Owners submit promotion requests') then
    create policy "Owners submit promotion requests"
      on public.promotion_requests for insert to authenticated
      with check (
        owner_id = auth.uid()
        and status = 'pending'
        and reviewed_at is null
        and reviewed_by is null
        and starts_at is null
        and expires_at is null
        and exists (
          select 1 from public.listings l
          where l.id = promotion_requests.listing_id
            and l.owner_id = auth.uid()
            and l.status = 'active'
        )
      );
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
do $$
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
end $$;

commit;

-- فحص تلقائي بعد الإعداد: يعرض حالة الصلاحيات المطلوبة دون كشف بيانات المستخدمين.
with checks(item, ok) as (
  select 'RLS listings', (select relrowsecurity from pg_class where oid='public.listings'::regclass)
  union all select 'RLS business_profiles', (select relrowsecurity from pg_class where oid='public.business_profiles'::regclass)
  union all select 'RLS admin_users', (select relrowsecurity from pg_class where oid='public.admin_users'::regclass)
  union all select 'RLS listing_reports', (select relrowsecurity from pg_class where oid='public.listing_reports'::regclass)
  union all select 'RLS promotion_requests', (select relrowsecurity from pg_class where oid='public.promotion_requests'::regclass)
  union all select 'anon reads active listings', has_table_privilege('anon','public.listings','SELECT')
  union all select 'anon reads public business profiles', has_table_privilege('anon','public.business_profiles','SELECT')
  union all select 'authenticated reads admin membership', has_table_privilege('authenticated','public.admin_users','SELECT')
  union all select 'authenticated manages own listings by RLS', has_table_privilege('authenticated','public.listings','INSERT') and has_table_privilege('authenticated','public.listings','UPDATE') and has_table_privilege('authenticated','public.listings','DELETE')
  union all select 'authenticated accesses business profiles', has_table_privilege('authenticated','public.business_profiles','SELECT') and has_table_privilege('authenticated','public.business_profiles','INSERT') and has_table_privilege('authenticated','public.business_profiles','UPDATE')
  union all select 'reports API grants', has_table_privilege('anon','public.listing_reports','INSERT') and has_table_privilege('authenticated','public.listing_reports','SELECT') and has_table_privilege('authenticated','public.listing_reports','UPDATE')
  union all select 'promotion requests API grants', has_table_privilege('authenticated','public.promotion_requests','SELECT') and has_table_privilege('authenticated','public.promotion_requests','INSERT') and has_table_privilege('authenticated','public.promotion_requests','UPDATE')
  union all select 'admin helper restricted to authenticated', to_regprocedure('public.is_directory_admin()') is not null and not has_function_privilege('anon','public.is_directory_admin()','EXECUTE') and has_function_privilege('authenticated','public.is_directory_admin()','EXECUTE')
  union all select 'approve RPC restricted to authenticated', to_regprocedure('public.approve_promotion_request(uuid)') is not null and not has_function_privilege('anon','public.approve_promotion_request(uuid)','EXECUTE') and has_function_privilege('authenticated','public.approve_promotion_request(uuid)','EXECUTE')
  union all select 'reject RPC restricted to authenticated', to_regprocedure('public.reject_promotion_request(uuid)') is not null and not has_function_privilege('anon','public.reject_promotion_request(uuid)','EXECUTE') and has_function_privilege('authenticated','public.reject_promotion_request(uuid)','EXECUTE')
  union all select 'public listing-images bucket', exists(select 1 from storage.buckets where id='listing-images' and public)
  union all select 'image upload owner policy', exists(select 1 from pg_policies where schemaname='storage' and tablename='objects' and policyname='Owners upload listing images')
)
select item, case when ok then 'OK' else 'CHECK REQUIRED' end as result
from checks
order by item;
-- لا تفعّل أي دوال أخرى لمجرد أنها موجودة.
