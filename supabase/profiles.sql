-- Setlists V2 (5) : « Les playlists de … », visibles seulement entre membres d'un même groupe
alter table public.lists add column if not exists on_profile boolean not null default false;
create or replace function public.co_member(u uuid) returns boolean language sql security definer stable set search_path = public as
$$ select exists (select 1 from group_members a join group_members b on a.group_id = b.group_id where a.user_id = me() and b.user_id = u) $$;
grant execute on function public.co_member(uuid) to authenticated;
drop policy if exists "listes miennes ou de mes groupes" on public.lists;
drop policy if exists "listes miennes, de mes groupes ou de mes copains" on public.lists;
create policy "listes miennes, de mes groupes ou de mes copains" on public.lists for select to authenticated
  using (owner = me() or in_any(group_ids) or (on_profile and co_member(owner)));
select count(*) filter (where on_profile) sur_profil, count(*) listes from public.lists;
