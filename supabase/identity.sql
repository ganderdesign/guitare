-- Setlists V2 (4) : une même personne sur plusieurs appareils
-- Chaque appareil a son compte anonyme ; un alias le rattache au compte principal de la personne.
create table if not exists public.aliases (
  uid uuid primary key references auth.users on delete cascade,
  main uuid not null references auth.users on delete cascade,
  at timestamptz default now()
);
alter table public.aliases enable row level security;

create or replace function public.me() returns uuid language sql security definer stable set search_path = public as
$$ select coalesce((select main from aliases where uid = auth.uid()), auth.uid()) $$;
grant execute on function public.me() to authenticated;

alter table public.profiles add column if not exists code text unique;

-- code personnel (6 caractères), affiché dans le profil, pour ajouter un autre appareil
create or replace function public.my_code() returns text language plpgsql security definer set search_path = public as
$$ declare c text; m uuid := me(); begin
  select code into c from profiles where id = m;
  if c is null then
    loop
      c := upper(translate(substr(md5(random()::text || clock_timestamp()::text), 1, 6), '01', 'XY'));
      exit when not exists (select 1 from profiles where code = c);
    end loop;
    update profiles set code = c where id = m;
  end if;
  return c; end $$;

-- rattacher cet appareil à la personne qui possède ce code ; ce qui a été créé sur l'appareil lui revient
create or replace function public.link_device(c text) returns table (id uuid, name text) language plpgsql security definer set search_path = public as
$$ declare m uuid; d uuid := auth.uid(); begin
  select p.id into m from profiles p where p.code = upper(trim(c));
  if m is null then raise exception 'code inconnu'; end if;
  if m <> d then
    update lists set owner = m where owner = d;
    update groups set owner = m where owner = d;
    insert into group_members (group_id, user_id, name, joined_at)
      select gm.group_id, m, gm.name, gm.joined_at from group_members gm where gm.user_id = d
      on conflict (group_id, user_id) do nothing;
    delete from group_members where user_id = d;
    update events set uid = m where uid = d;
    update aliases set main = m where main = d;
    insert into aliases (uid, main) values (d, m) on conflict (uid) do update set main = excluded.main, at = now();
    delete from profiles where profiles.id = d;
  end if;
  return query select p.id, p.name from profiles p where p.id = m; end $$;
grant execute on function public.my_code(), public.link_device(text) to authenticated;

-- toutes les règles d'accès raisonnent sur la personne, plus sur l'appareil
alter table public.lists alter column owner set default public.me();
alter table public.groups alter column owner set default public.me();
alter table public.group_members alter column user_id set default public.me();
alter table public.events alter column uid set default public.me();
alter table public.songs alter column added_by set default public.me();

create or replace function public.is_member(g uuid) returns boolean language sql security definer set search_path = public stable as
$$ select exists (select 1 from group_members where group_id = g and user_id = me()) $$;
create or replace function public.in_any(gs uuid[]) returns boolean language sql security definer set search_path = public stable as
$$ select exists (select 1 from group_members where group_id = any(gs) and user_id = me()) $$;
create or replace function public.join_group(code text, who text) returns uuid language plpgsql security definer set search_path = public as
$$ declare g uuid; begin
  select id into g from groups where invite = code;
  if g is null then raise exception 'invitation inconnue'; end if;
  insert into group_members (group_id, user_id, name) values (g, me(), who)
    on conflict (group_id, user_id) do update set name = excluded.name;
  return g; end $$;

drop policy if exists "mon profil" on public.profiles;
drop policy if exists "modifier mon profil" on public.profiles;
create policy "mon profil" on public.profiles for insert to authenticated with check (id = me());
create policy "modifier mon profil" on public.profiles for update to authenticated using (id = me());

drop policy if exists "creer mes listes" on public.lists;
drop policy if exists "supprimer mes listes" on public.lists;
drop policy if exists "listes miennes ou de mes groupes" on public.lists;
drop policy if exists "modifier : auteur, ou groupe si collaborative" on public.lists;
create policy "creer mes listes" on public.lists for insert to authenticated with check (owner = me());
create policy "supprimer mes listes" on public.lists for delete to authenticated using (owner = me());
create policy "listes miennes ou de mes groupes" on public.lists for select to authenticated using (owner = me() or in_any(group_ids));
create policy "modifier : auteur, ou groupe si collaborative" on public.lists for update to authenticated
  using (owner = me() or (collab and in_any(group_ids))) with check (owner = me() or (collab and in_any(group_ids)));

drop policy if exists "groupes visibles par leurs membres" on public.groups;
drop policy if exists "creer un groupe" on public.groups;
drop policy if exists "le createur renomme" on public.groups;
drop policy if exists "le createur supprime" on public.groups;
create policy "groupes visibles par leurs membres" on public.groups for select to authenticated using (is_member(id) or owner = me());
create policy "creer un groupe" on public.groups for insert to authenticated with check (owner = me());
create policy "le createur renomme" on public.groups for update to authenticated using (owner = me());
create policy "le createur supprime" on public.groups for delete to authenticated using (owner = me());

drop policy if exists "le createur s'ajoute" on public.group_members;
drop policy if exists "partir ou retirer un membre" on public.group_members;
create policy "le createur s'ajoute" on public.group_members for insert to authenticated with check (user_id = me() and exists (select 1 from groups g where g.id = group_id and g.owner = me()));
create policy "partir ou retirer un membre" on public.group_members for delete to authenticated using (user_id = me() or exists (select 1 from groups g where g.id = group_id and g.owner = me()));

drop policy if exists "noter un evenement" on public.events;
create policy "noter un evenement" on public.events for insert to authenticated with check (uid = me());

-- état : profils portant le même prénom (doublons créés depuis un autre appareil)
select lower(name) prenom, count(*) comptes from profiles group by 1 having count(*) > 1;
