-- POS PRO | Publicación de catálogos y registro de órdenes de pago; revisar políticas de acceso.
-- Run after schema.sql. No secret keys or merchant credentials in the client.
create table if not exists public.pos_catalogs(
 owner uuid primary key references auth.users(id) on delete cascade,
 id uuid not null unique default gen_random_uuid(),
 payload jsonb not null check(jsonb_typeof(payload)='object' and octet_length(payload::text)<=6000000)
);
alter table public.pos_catalogs enable row level security;
revoke all on public.pos_catalogs from anon, authenticated;
grant select,insert,update,delete on public.pos_catalogs to authenticated;
drop policy if exists "Catalog owner" on public.pos_catalogs;
create policy "Catalog owner" on public.pos_catalogs for all to authenticated using(owner=auth.uid()) with check(owner=auth.uid());
-- Anonymous access to one intentionally published snapshot, not the table or any backups.
create or replace function public.read_pos_catalog(p_id uuid) returns jsonb
language sql stable security definer set search_path='' as $$
 select payload from public.pos_catalogs where id=p_id;
$$;
revoke all on function public.read_pos_catalog(uuid) from public;
grant execute on function public.read_pos_catalog(uuid) to anon,authenticated;

-- Only a trusted server/operator can create mappings or confirm orders.
-- Provider order ids are globally unique for this single configured merchant.
create table if not exists public.pos_payment_orders(
 provider_id text primary key check(provider_id ~ '^ord_(test|live)_[a-zA-Z0-9]+$'),
 owner uuid not null references auth.users(id) on delete cascade,
 reference text not null check(length(reference) between 1 and 120),
 amount integer not null check(amount>0),
 currency text not null default 'PEN' check(currency='PEN'),
 environment text not null check(environment in ('test','live')),
 status text not null default 'pending' check(status in ('pending','paid')),
 created_at timestamptz not null default now(),
 verified_at timestamptz,
 check(provider_id like 'ord_'||environment||'_%')
);
alter table public.pos_payment_orders enable row level security;
revoke all on public.pos_payment_orders from anon,authenticated;
grant select on public.pos_payment_orders to authenticated;
drop policy if exists "Read own orders" on public.pos_payment_orders;
create policy "Read own orders" on public.pos_payment_orders for select to authenticated using(owner=auth.uid());
grant select,insert,update on public.pos_payment_orders to service_role;
do $$ begin
 if not exists(select 1 from pg_publication_tables where pubname='supabase_realtime' and schemaname='public' and tablename='pos_payment_orders') then
  alter publication supabase_realtime add table public.pos_payment_orders;
 end if;
end $$;
