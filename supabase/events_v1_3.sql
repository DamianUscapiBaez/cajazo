-- POS PRO | Infraestructura de eventos remotos; revisar permisos antes de desplegar.
-- Private, idempotent metadata events. No customer names, amounts or images.
create table if not exists public.pos_events (
 owner uuid not null default auth.uid() references auth.users(id) on delete cascade,
 event_id text not null check(length(event_id) between 1 and 64),
 kind text not null check(kind in ('sale.changed','stock.changed','photo.changed','cash.changed','business.changed')),
 created_local text not null check(length(created_local)<=32),
 created_at timestamptz not null default now(),
 primary key(owner,event_id)
);
alter table public.pos_events enable row level security;
revoke all on public.pos_events from anon, authenticated;
grant select, insert on public.pos_events to authenticated;
drop policy if exists "Owner reads events" on public.pos_events;
create policy "Owner reads events" on public.pos_events for select to authenticated using(owner=auth.uid());
drop policy if exists "Owner inserts events" on public.pos_events;
create policy "Owner inserts events" on public.pos_events for insert to authenticated with check(owner=auth.uid());
do $$ begin
 if not exists(select 1 from pg_publication_tables where pubname='supabase_realtime' and schemaname='public' and tablename='pos_events') then
   alter publication supabase_realtime add table public.pos_events;
 end if;
end $$;
