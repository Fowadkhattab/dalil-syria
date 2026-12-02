-- فحص نهائي للتهيئة: قراءة فقط، لا يغيّر أي بيانات أو إعدادات.
with required_tables(table_name) as (
  values ('listings'),('business_profiles'),('admin_users'),('listing_reports'),('promotion_requests')
),
table_checks as (
  select
    'TABLE ' || r.table_name as item,
    case when c.oid is null then 'MISSING'
         when c.relrowsecurity then 'OK - exists, RLS enabled'
         else 'WARNING - RLS disabled' end as result
  from required_tables r
  left join pg_class c on c.oid = to_regclass('public.' || r.table_name)
),
grant_checks as (
  select
    'API GRANT ' || r.table_name as item,
    case when has_table_privilege('anon','public.'||r.table_name,'SELECT') then 'OK - anon SELECT'
         else 'WARNING - anon SELECT missing' end as result
  from required_tables r
  where r.table_name in ('listings','business_profiles')
),
storage_check as (
  select 'STORAGE listing-images' as item,
    case when exists(select 1 from storage.buckets where id='listing-images' and public)
         then 'OK - public bucket exists'
         else 'WARNING - bucket missing or not public' end as result
),
storage_policy_check as (
  select 'STORAGE upload policy' as item,
    case when exists(select 1 from pg_policies where schemaname='storage' and tablename='objects' and policyname='Owners upload listing images')
         then 'OK - upload policy exists'
         else 'WARNING - upload policy missing' end as result
),
function_checks as (
  select 'RPC ' || f.fn as item,
    case when to_regprocedure('public.'||f.fn||'(uuid)') is not null then 'OK - function exists'
         else 'WARNING - function missing' end as result
  from (values ('approve_promotion_request'),('reject_promotion_request')) f(fn)
)
select * from table_checks
union all select * from grant_checks
union all select * from storage_check
union all select * from storage_policy_check
union all select * from function_checks
order by item;
