-- Setlists V2 (7) : la pratique suit la personne sur tous ses appareils, visible par elle seule
create table if not exists public.pratique (
  uid uuid primary key default public.me() references auth.users on delete cascade,
  data jsonb not null default '{}'::jsonb,
  updated_at timestamptz default now()
);
alter table public.pratique enable row level security;
grant select, insert, update on public.pratique to authenticated;
drop policy if exists "ma pratique" on public.pratique;
create policy "ma pratique" on public.pratique for all to authenticated using (uid = me()) with check (uid = me());
-- link_device : la pratique faite sur un appareil avant de le relier revient aussi à la personne
select count(*) from public.pratique;
