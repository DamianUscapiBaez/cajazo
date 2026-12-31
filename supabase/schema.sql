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
drop policy if exists "Cajita lee sus fotos" on storage.objects;
create policy "Cajita lee sus fotos" on storage.objects for select to authenticated
 using(bucket_id='fotos' and (storage.foldername(name))[1]=auth.uid()::text);
drop policy if exists "Cajazo sube sus fotos" on storage.objects;
drop policy if exists "Cajita sube sus fotos" on storage.objects;
create policy "Cajita sube sus fotos" on storage.objects for insert to authenticated
 with check(bucket_id='fotos' and (storage.foldername(name))[1]=auth.uid()::text);
drop policy if exists "Cajazo borra sus fotos" on storage.objects;
drop policy if exists "Cajita borra sus fotos" on storage.objects;
create policy "Cajita borra sus fotos" on storage.objects for delete to authenticated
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

-- Eliminar la cuenta desde la app. Cada persona solo puede borrar la suya; la
-- copia y los eventos se van con ella. La app borra antes las fotos.
create or replace function public.delete_my_account() returns boolean
language plpgsql security definer set search_path='' as $$
begin
 if auth.uid() is null then raise exception 'Not signed in'; end if;
 if exists(select 1 from storage.objects where bucket_id='fotos'
   and (storage.foldername(name))[1]=auth.uid()::text) then raise exception 'Photos pending'; end if;
 delete from auth.users where id=auth.uid();
 return found;
end $$;
revoke all on function public.delete_my_account() from public,anon;
grant execute on function public.delete_my_account() to authenticated;

-- Aviso de versión nueva. Una sola fila, que se edita en Table Editor cada vez
-- que publiques. La app avisa si `compilacion` es mayor que la instalada.
create table if not exists public.app_version (
 id integer primary key default 1 check(id=1),
 compilacion integer not null,
 version text not null,
 novedades text not null default '',
 enlace text not null default ''
);
alter table public.app_version enable row level security;
revoke all on public.app_version from anon, authenticated;
grant select on public.app_version to anon, authenticated;
drop policy if exists "Todos leen la version" on public.app_version;
create policy "Todos leen la version" on public.app_version for select to anon, authenticated using(true);
insert into public.app_version(id,compilacion,version) values(1,61,'1.33.0') on conflict(id) do nothing;

-- Avisos de Yape y Plin entre equipos de una misma cuenta. El celular que recibe
-- el pago lo envía con su propia llave (aquí solo se guarda su huella); la web y
-- los demás equipos lo leen con su sesión. Se borran a los dos días.
create table if not exists public.pos_payment_keys (
 key_hash text primary key,
 owner uuid not null references auth.users(id) on delete cascade,
 created_at timestamptz not null default now()
);
alter table public.pos_payment_keys enable row level security;
revoke all on public.pos_payment_keys from anon, authenticated;
create table if not exists public.pos_payments (
 owner uuid not null references auth.users(id) on delete cascade,
 id text not null check(length(id) between 8 and 80),
 app text not null check(app in ('yape','plin')),
 sender text not null default '',
 cents bigint not null check(cents between 1 and 100000000),
 code text not null default '',
 paid_at timestamptz not null,
 used boolean not null default false,
 primary key(owner,id)
);
alter table public.pos_payments enable row level security;
revoke all on public.pos_payments from anon, authenticated;
grant select on public.pos_payments to authenticated;
drop policy if exists "Owner reads payments" on public.pos_payments;
create policy "Owner reads payments" on public.pos_payments for select to authenticated using(owner=auth.uid());

create or replace function public.add_payment_key(p_key text) returns boolean
language plpgsql security definer set search_path='' as $$
begin
 if auth.uid() is null or length(p_key)<40 then raise exception 'Invalid key'; end if;
 insert into public.pos_payment_keys(key_hash,owner)
  values(encode(sha256(convert_to(p_key,'UTF8')),'hex'),auth.uid());
 delete from public.pos_payment_keys where owner=auth.uid() and key_hash not in
  (select key_hash from public.pos_payment_keys where owner=auth.uid() order by created_at desc limit 5);
 return true;
end $$;
create or replace function public.push_payment(p_key text,p_id text,p_app text,p_sender text,p_cents bigint,p_code text,p_at bigint) returns boolean
language plpgsql security definer set search_path='' as $$
declare v_owner uuid;
begin
 select owner into v_owner from public.pos_payment_keys where key_hash=encode(sha256(convert_to(p_key,'UTF8')),'hex');
 if v_owner is null then return false; end if;
 delete from public.pos_payments where owner=v_owner and paid_at<now()-interval '2 days';
 insert into public.pos_payments(owner,id,app,sender,cents,code,paid_at)
  values(v_owner,p_id,p_app,left(coalesce(p_sender,''),60),p_cents,left(coalesce(p_code,''),8),to_timestamp(p_at/1000.0))
  on conflict do nothing;
 return true;
end $$;
create or replace function public.use_payments(p_ids text[]) returns void
language sql security definer set search_path='' as $$
 update public.pos_payments set used=true where owner=auth.uid() and id=any(p_ids)
$$;
revoke all on function public.add_payment_key(text), public.use_payments(text[]) from public,anon;
revoke all on function public.push_payment(text,text,text,text,bigint,text,bigint) from public;
grant execute on function public.add_payment_key(text), public.use_payments(text[]) to authenticated;
grant execute on function public.push_payment(text,text,text,text,bigint,text,bigint) to anon, authenticated;
