-- Setlists V2 : profils, listes (publiques ou privées), bibliothèque commune de fiches
create table if not exists public.profiles (
  id uuid primary key references auth.users on delete cascade,
  name text not null check (char_length(name) between 1 and 40),
  created_at timestamptz default now()
);
create table if not exists public.lists (
  id uuid primary key default gen_random_uuid(),
  owner uuid not null default auth.uid() references auth.users on delete cascade,
  name text not null check (char_length(name) between 1 and 80),
  year int,
  is_public boolean not null default false,
  songs jsonb not null default '[]'::jsonb,
  created_at timestamptz default now(),
  updated_at timestamptz default now()
);
create table if not exists public.songs (
  key text primary key,
  a text not null,
  t text not null,
  data jsonb not null default '{}'::jsonb,
  status text not null default 'pending' check (status in ('pending','partial','complete')),
  added_by uuid default auth.uid() references auth.users on delete set null,
  created_at timestamptz default now(),
  updated_at timestamptz default now()
);
alter table public.profiles enable row level security;
alter table public.lists enable row level security;
alter table public.songs enable row level security;

grant usage on schema public to anon, authenticated;
grant select on public.profiles, public.lists, public.songs to anon, authenticated;
grant insert, update on public.profiles to authenticated;
grant insert, update, delete on public.lists to authenticated;
grant insert, update on public.songs to authenticated;

create policy "profils visibles" on public.profiles for select using (true);
create policy "mon profil" on public.profiles for insert to authenticated with check (id = auth.uid());
create policy "modifier mon profil" on public.profiles for update to authenticated using (id = auth.uid());

create policy "listes publiques ou miennes" on public.lists for select using (is_public or owner = auth.uid());
create policy "creer mes listes" on public.lists for insert to authenticated with check (owner = auth.uid());
create policy "modifier mes listes" on public.lists for update to authenticated using (owner = auth.uid()) with check (owner = auth.uid());
create policy "supprimer mes listes" on public.lists for delete to authenticated using (owner = auth.uid());

create policy "fiches visibles par tous" on public.songs for select using (true);
create policy "ajouter une fiche" on public.songs for insert to authenticated with check (true);
create policy "completer une fiche" on public.songs for update to authenticated using (true) with check (true);

-- (2) auteur des listes, origine, statistiques d'usage
alter table public.lists add column if not exists src text;
alter table public.lists add column if not exists owner_name text;
create table if not exists public.events (id bigserial primary key, uid uuid default auth.uid() references auth.users on delete set null, name text, kind text not null, ref text, at timestamptz default now());
alter table public.events enable row level security;
grant insert on public.events to authenticated;
grant usage, select on sequence public.events_id_seq to authenticated;
create policy "noter un evenement" on public.events for insert to authenticated with check (uid = auth.uid());
-- vues stats_qui et stats_morceaux : lisibles dans le tableau de bord uniquement
