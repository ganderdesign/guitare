-- Setlists V2 (6) : statistiques d'usage, réservées à Greg
create or replace function public.admin_stats() returns json language plpgsql security definer stable set search_path = public as
$$ declare r json; begin
  if me() is distinct from 'ca1931f5-5f4a-4f77-81cc-f15824a51ccc'::uuid then raise exception 'réservé'; end if;
  select json_build_object(
    'people', (select coalesce(json_agg(x order by x.last desc nulls last), '[]') from (
       select p.name, p.created_at as first, max(e.at) as last,
         count(*) filter (where e.kind = 'open') as opens, count(*) filter (where e.kind = 'song') as songs,
         count(*) filter (where e.kind = 'seance') as seances, count(*) filter (where e.kind = 'playall') as playall,
         count(*) filter (where e.at > now() - interval '7 days') as week,
         coalesce(sum(case when e.kind = 'duree' and e.ref ~ '^[0-9]+$' then e.ref::int end), 0) as secs
       from profiles p left join events e on e.uid = p.id group by p.id, p.name, p.created_at) x),
    'days', (select coalesce(json_agg(x order by x.d), '[]') from (
       select (at at time zone 'Europe/Paris')::date as d, count(distinct uid) as people, count(*) filter (where kind = 'open') as opens, count(*) filter (where kind = 'song') as songs
       from events where at > now() - interval '30 days' group by 1) x),
    'songs', (select coalesce(json_agg(x), '[]') from (
       select ref, count(*) as n, count(distinct uid) as people from events where kind = 'song' and at > now() - interval '30 days' group by ref order by n desc limit 15) x),
    'pages', (select coalesce(json_agg(x), '[]') from (
       select ref, count(*) as n, count(distinct uid) as people from events where kind = 'vue' and at > now() - interval '30 days' group by ref order by n desc) x),
    'devices', (select coalesce(json_agg(x), '[]') from (
       select ref, count(*) as n from events where kind = 'open' and ref is not null and at > now() - interval '30 days' group by ref order by n desc) x),
    'hours', (select coalesce(json_agg(x), '[]') from (
       select extract(hour from at at time zone 'Europe/Paris')::int as h, count(*) as n from events where kind = 'open' and at > now() - interval '30 days' group by 1) x),
    'dur', (select json_build_object('n', count(*), 'avg', avg(ref::int), 'total', sum(ref::int)) from events where kind = 'duree' and ref ~ '^[0-9]+$' and at > now() - interval '30 days'),
    'kinds', (select coalesce(json_object_agg(kind, n), '{}') from (select kind, count(*) as n from events where at > now() - interval '30 days' and kind not in ('vue','duree') group by kind) x),
    'totals', json_build_object('people', (select count(*) from profiles), 'lists', (select count(*) from lists),
       'shared', (select count(*) from lists where cardinality(group_ids) > 0), 'onprofile', (select count(*) from lists where on_profile),
       'groups', (select count(*) from groups), 'songs', (select count(*) from songs), 'grids', (select count(*) from songs where data ? 'grid'))
  ) into r; return r; end $$;
grant execute on function public.admin_stats() to authenticated;
select proname from pg_proc where proname = 'admin_stats';
