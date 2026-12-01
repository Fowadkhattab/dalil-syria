-- دليل سوريا: ملف اسم المحل العام
-- شغّل هذا الملف مرة واحدة من Supabase > SQL Editor.

create table if not exists public.business_profiles (
  user_id uuid primary key references auth.users(id) on delete cascade,
  business_name text not null check (char_length(trim(business_name)) between 2 and 120),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

alter table public.business_profiles enable row level security;

grant select on public.business_profiles to anon, authenticated;
grant insert, update on public.business_profiles to authenticated;

drop policy if exists "Business profiles are public" on public.business_profiles;
create policy "Business profiles are public"
on public.business_profiles for select
to anon, authenticated
using (true);

drop policy if exists "Owners insert own business profile" on public.business_profiles;
create policy "Owners insert own business profile"
on public.business_profiles for insert
to authenticated
with check (auth.uid() = user_id);

drop policy if exists "Owners update own business profile" on public.business_profiles;
create policy "Owners update own business profile"
on public.business_profiles for update
to authenticated
using (auth.uid() = user_id)
with check (auth.uid() = user_id);

-- إنشاء ملف المحل تلقائياً عند التسجيل اعتماداً على الاسم الذي أدخله صاحبه.
create or replace function public.create_business_profile_for_new_user()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  shop_name text;
begin
  shop_name := nullif(trim(new.raw_user_meta_data ->> 'business_name'), '');
  if shop_name is not null then
    insert into public.business_profiles (user_id, business_name)
    values (new.id, shop_name)
    on conflict (user_id) do update
      set business_name = excluded.business_name,
          updated_at = now();
  end if;
  return new;
end;
$$;

drop trigger if exists on_auth_user_created_business_profile on auth.users;
create trigger on_auth_user_created_business_profile
after insert on auth.users
for each row execute procedure public.create_business_profile_for_new_user();

-- تعبئة أسماء الحسابات القديمة من أول إعلان منشور لكل صاحب محل.
insert into public.business_profiles (user_id, business_name)
select distinct on (owner_id) owner_id, name
from public.listings
where owner_id is not null and nullif(trim(name), '') is not null
order by owner_id, created_at asc
on conflict (user_id) do nothing;
