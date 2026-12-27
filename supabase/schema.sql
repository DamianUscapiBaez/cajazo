-- POS PRO | Esquema base de almacenamiento remoto y políticas de acceso.
-- Run once in a new Supabase project. One private snapshot per owner.
create table if not exists public.pos_backups (
 owner uuid primary key references auth.users(id) on delete cascade,
 version bigint not null default 1,
 payload jsonb not null,
 updated_at timestamptz not null default now()
);
alter table public.pos_backups enable row level security;
revoke all on public.pos_backups from anon, authenticated;
grant select on public.pos_backups to authenticated;
drop policy if exists "Owner reads backup" on public.pos_backups;
create policy "Owner reads backup" on public.pos_backups for select to authenticated using (owner=auth.uid());
create or replace function public.save_pos_backup(p_expected bigint,p_payload jsonb) returns boolean
language plpgsql security definer set search_path='' as $$
declare n integer;
begin
 if auth.uid() is null or jsonb_typeof(p_payload)<>'object' or octet_length(p_payload::text)>25000000 then raise exception 'Invalid backup'; end if;
 if p_expected=0 then
 insert into public.pos_backups(owner,payload) values(auth.uid(),p_payload) on conflict do nothing;
 else
 update public.pos_backups set payload=p_payload,version=version+1,updated_at=now() where owner=auth.uid() and version=p_expected;
 end if;
 get diagnostics n=row_count;
 return n=1;
end $$;
revoke all on function public.save_pos_backup(bigint,jsonb) from public,anon;
grant execute on function public.save_pos_backup(bigint,jsonb) to authenticated;

-- Fotos de la copia: archivos privados, cada cuenta solo en su carpeta.
insert into storage.buckets(id,name,public,file_size_limit)
 values('fotos','fotos',false,3000000) on conflict(id) do nothing;
drop policy if exists "Cajazo lee sus fotos" on storage.objects;
create policy "Cajazo lee sus fotos" on storage.objects for select to authenticated
 using(bucket_id='fotos' and (storage.foldername(name))[1]=auth.uid()::text);
drop policy if exists "Cajazo sube sus fotos" on storage.objects;
create policy "Cajazo sube sus fotos" on storage.objects for insert to authenticated
 with check(bucket_id='fotos' and (storage.foldername(name))[1]=auth.uid()::text);
drop policy if exists "Cajazo borra sus fotos" on storage.objects;
create policy "Cajazo borra sus fotos" on storage.objects for delete to authenticated
 using(bucket_id='fotos' and (storage.foldername(name))[1]=auth.uid()::text);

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
