-- Separate directory administrators from seller accounts.
-- Staged migration: review and apply only after testing in Supabase.
-- Existing admin business_profiles rows are intentionally preserved.
begin;

-- Administrators retain read/update/delete management powers, but do not
-- receive seller insert/update rights through the listings owner policies.
drop policy if exists "Admins manage listings" on public.listings;
create policy "Admins read all listings"
  on public.listings for select to authenticated
  using (public.is_directory_admin());

create policy "Admins update listings"
  on public.listings for update to authenticated
  using (public.is_directory_admin())
  with check (public.is_directory_admin());

-- Seller insert is reserved for non-admin authenticated users.
drop policy if exists "Authenticated owners insert own listings" on public.listings;
create policy "Authenticated owners insert own listings"
  on public.listings for insert to authenticated
  with check (
    auth.uid() = owner_id
    and status = 'active'
    and is_featured = false
    and not public.is_directory_admin()
  );

-- Seller updates are reserved for non-admin owners.
drop policy if exists "Owners update own listings safely" on public.listings;
create policy "Owners update own listings safely"
  on public.listings for update to authenticated
  using (auth.uid() = owner_id and not public.is_directory_admin())
  with check (auth.uid() = owner_id and not public.is_directory_admin());

-- Seller business profiles cannot be created or edited by administrator accounts.
drop policy if exists "Owners insert own business profile" on public.business_profiles;
create policy "Owners insert own business profile"
  on public.business_profiles for insert to authenticated
  with check (auth.uid() = user_id and not public.is_directory_admin());

drop policy if exists "Owners update own business profile" on public.business_profiles;
create policy "Owners update own business profile"
  on public.business_profiles for update to authenticated
  using (auth.uid() = user_id and not public.is_directory_admin())
  with check (auth.uid() = user_id and not public.is_directory_admin());

commit;

-- Verification: inspect resulting policies. Existing profile data is not deleted.
select tablename, policyname, cmd, roles, qual, with_check
from pg_policies
where schemaname = 'public'
  and tablename in ('listings', 'business_profiles')
order by tablename, policyname;
