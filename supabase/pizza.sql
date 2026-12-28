-- Speicher für die Silvester-Pizza. Zugriff nur über die drei Funktionen.
create table public.pizza_gaeste (
  gast text primary key check (gast ~ '^[a-f0-9]{32}$'),
  name text not null check (char_length(name) between 1 and 30),
  wahl text[] not null default '{}',
  notiz text not null default '' check (char_length(notiz) <= 200),
  erstellt timestamptz not null default now()
);
alter table public.pizza_gaeste enable row level security;
revoke all on public.pizza_gaeste from anon, authenticated;

-- Liefert alle Antworten, aber nie Namen oder die geheimen Gast-Schlüssel.
create function public.pizza_liste(p_gast text) returns jsonb
language sql stable security definer set search_path = '' as $$
  select coalesce(jsonb_agg(jsonb_build_object(
    'name', 'Gast', 'wahl', g.wahl, 'notiz', g.notiz, 'ich', g.gast = p_gast) order by g.erstellt), '[]'::jsonb)
  from public.pizza_gaeste g
$$;

create function public.pizza_sichern(p_gast text, p_name text, p_wahl text[], p_notiz text) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare n text := left(btrim(p_name), 30);
begin
  if p_gast is null or p_gast !~ '^[a-f0-9]{32}$' then raise exception 'Ungültige Anfrage'; end if;
  if coalesce(n, '') = '' then raise exception 'Bitte gib deinen Namen ein.'; end if;
  perform pg_catalog.pg_advisory_xact_lock(311226);
  if not exists (select 1 from public.pizza_gaeste where gast = p_gast)
     and (select count(*) from public.pizza_gaeste) >= 60 then raise exception 'Die Liste ist voll.'; end if;
  insert into public.pizza_gaeste as g (gast, name, wahl, notiz)
  values (p_gast, n,
    array(select left(btrim(z), 30) from unnest(p_wahl) with ordinality u(z, i) where btrim(z) <> '' order by i limit 40),
    left(btrim(coalesce(p_notiz, '')), 200))
  on conflict (gast) do update set name = excluded.name, wahl = excluded.wahl, notiz = excluded.notiz;
  return public.pizza_liste(p_gast);
end $$;

create function public.pizza_loeschen(p_gast text) returns jsonb
language plpgsql security definer set search_path = '' as $$
begin
  delete from public.pizza_gaeste where gast = p_gast;
  return public.pizza_liste(p_gast);
end $$;

revoke all on function public.pizza_liste(text), public.pizza_sichern(text, text, text[], text), public.pizza_loeschen(text) from public;
grant execute on function public.pizza_liste(text), public.pizza_sichern(text, text, text[], text), public.pizza_loeschen(text) to anon;

-- Aufräumen nach Silvester:
-- drop function public.pizza_sichern, public.pizza_loeschen, public.pizza_liste; drop table public.pizza_gaeste;
