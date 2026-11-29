-- Setlists V2 (3) : groupes, membres, invitations, listes partagées par groupe
create table if not exists public.groups (
  id uuid primary key default gen_random_uuid(),
  name text not null check (char_length(name) between 1 and 60),
  owner uuid not null default auth.uid() references auth.users on delete cascade,
  invite text unique not null default substr(md5(random()::text || clock_timestamp()::text), 1, 12),
  created_at timestamptz default now()
);
create table if not exists public.group_members (
  group_id uuid references public.groups on delete cascade,
  user_id uuid not null default auth.uid() references auth.users on delete cascade,
  name text,
  joined_at timestamptz default now(),
  primary key (group_id, user_id)
);
alter table public.lists add column if not exists group_ids uuid[] not null default '{}';
alter table public.lists add column if not exists collab boolean not null default false;

create or replace function public.is_member(g uuid) returns boolean language sql security definer set search_path = public stable as
$$ select exists (select 1 from group_members where group_id = g and user_id = auth.uid()) $$;
create or replace function public.in_any(gs uuid[]) returns boolean language sql security definer set search_path = public stable as
$$ select exists (select 1 from group_members where group_id = any(gs) and user_id = auth.uid()) $$;

alter table public.groups enable row level security;
alter table public.group_members enable row level security;
grant select, insert, update, delete on public.groups to authenticated;
grant select, insert, delete on public.group_members to authenticated;

create policy "groupes visibles par leurs membres" on public.groups for select to authenticated using (is_member(id) or owner = auth.uid());
create policy "creer un groupe" on public.groups for insert to authenticated with check (owner = auth.uid());
create policy "le createur renomme" on public.groups for update to authenticated using (owner = auth.uid());
create policy "le createur supprime" on public.groups for delete to authenticated using (owner = auth.uid());
create policy "membres visibles entre membres" on public.group_members for select to authenticated using (is_member(group_id));
create policy "le createur s'ajoute" on public.group_members for insert to authenticated with check (user_id = auth.uid() and exists (select 1 from groups g where g.id = group_id and g.owner = auth.uid()));
create policy "partir ou retirer un membre" on public.group_members for delete to authenticated using (user_id = auth.uid() or exists (select 1 from groups g where g.id = group_id and g.owner = auth.uid()));

create or replace function public.join_group(code text, who text) returns uuid language plpgsql security definer set search_path = public as
$$ declare g uuid; begin
  select id into g from groups where invite = code;
  if g is null then raise exception 'invitation inconnue'; end if;
  insert into group_members (group_id, user_id, name) values (g, auth.uid(), who)
    on conflict (group_id, user_id) do update set name = excluded.name;
  return g; end $$;
create or replace function public.group_preview(code text) returns table (name text, members bigint) language sql security definer set search_path = public stable as
$$ select g.name, (select count(*) from group_members m where m.group_id = g.id) from groups g where g.invite = code $$;
grant execute on function public.join_group(text, text), public.group_preview(text), public.is_member(uuid), public.in_any(uuid[]) to authenticated;

-- listes : visibles par leur auteur et par les membres des groupes où elles sont partagées
drop policy if exists "listes publiques ou miennes" on public.lists;
drop policy if exists "modifier mes listes" on public.lists;
create policy "listes miennes ou de mes groupes" on public.lists for select to authenticated using (owner = auth.uid() or in_any(group_ids));
create policy "modifier : auteur, ou groupe si collaborative" on public.lists for update to authenticated
  using (owner = auth.uid() or (collab and in_any(group_ids))) with check (owner = auth.uid() or (collab and in_any(group_ids)));
revoke select on public.lists from anon;

-- groupe Pop Club pour Greg, et rangement de ses listes déjà partagées
do $$ declare me uuid; g uuid; begin
  select id into me from profiles where name ilike 'greg' order by created_at limit 1;
  if me is not null and not exists (select 1 from groups where owner = me and name = 'Pop Club') then
    insert into groups (name, owner) values ('Pop Club', me) returning id into g;
    insert into group_members (group_id, user_id, name) values (g, me, 'Greg');
    update lists set group_ids = array[g] where owner = me and is_public;
  end if; end $$;
select g.name, g.invite, (select count(*) from group_members m where m.group_id = g.id) membres, (select count(*) from lists l where g.id = any(l.group_ids)) listes from groups g;
