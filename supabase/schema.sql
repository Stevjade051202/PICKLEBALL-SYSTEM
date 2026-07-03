-- BookMe anonymous customer booking schema
-- WARNING: This reset script replaces the previous BookMe tables and their data.
create extension if not exists pgcrypto;

drop view if exists public.available_time_slots cascade;
drop function if exists public.create_public_booking(text,text,uuid,uuid,text) cascade;
drop function if exists public.admin_update_booking(uuid,text,text) cascade;
drop function if exists public.admin_update_booking(uuid,text) cascade;
drop function if exists public.is_admin() cascade;
drop function if exists public.get_public_booking_status(text,text) cascade;
drop table if exists public.payments cascade;
drop table if exists public.bookings cascade;
drop table if exists public.time_slots cascade;
drop table if exists public.courts cascade;
drop table if exists public.profiles cascade;
drop table if exists public.admin_profiles cascade;
drop type if exists public.booking_status cascade;
drop type if exists public.payment_status cascade;
drop type if exists public.payment_method cascade;
drop type if exists public.user_role cascade;
drop type if exists public.court_status cascade;
drop type if exists public.slot_status cascade;

create type public.booking_status as enum ('Pending','Confirmed','Cancelled');
create type public.payment_status as enum ('Pending','Paid','Rejected');
create type public.payment_method as enum ('Cash','GCash','Maya','Card');
create type public.court_status as enum ('Available','Unavailable');
create type public.slot_status as enum ('Available','Pending','Booked','Unavailable');

create table public.admin_profiles (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null unique references auth.users(id) on delete cascade,
  full_name text not null,
  role text not null default 'admin' check (role = 'admin'),
  created_at timestamptz not null default now()
);

create table public.courts (
  id uuid primary key default gen_random_uuid(),
  court_name text not null,
  location text not null,
  price_per_hour numeric(10,2) not null check (price_per_hour >= 0),
  status public.court_status not null default 'Available',
  image_url text,
  created_at timestamptz not null default now()
);

create table public.time_slots (
  id uuid primary key default gen_random_uuid(),
  court_id uuid not null references public.courts(id) on delete cascade,
  slot_date date not null,
  start_time time not null,
  end_time time not null,
  status public.slot_status not null default 'Available',
  created_at timestamptz not null default now(),
  constraint valid_slot_time check (end_time > start_time),
  constraint unique_court_slot unique (court_id, slot_date, start_time, end_time)
);

create table public.bookings (
  id uuid primary key default gen_random_uuid(),
  reference text not null unique default ('BM-' || upper(substr(replace(gen_random_uuid()::text, '-', ''), 1, 8))),
  customer_nickname text not null check (char_length(trim(customer_nickname)) between 2 and 60),
  customer_phone text not null check (customer_phone ~ '^\+?[0-9][0-9 -]{7,19}$'),
  court_id uuid not null references public.courts(id),
  time_slot_id uuid not null references public.time_slots(id),
  slot_date date not null,
  start_time time not null,
  end_time time not null,
  total_price numeric(10,2) not null check (total_price >= 0),
  payment_method public.payment_method not null,
  payment_status public.payment_status not null default 'Pending',
  booking_status public.booking_status not null default 'Pending',
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

-- A pending or confirmed booking owns its slot. This remains safe under concurrent requests.
create unique index one_active_booking_per_slot
  on public.bookings (court_id, slot_date, start_time, end_time)
  where booking_status in ('Pending','Confirmed');
create index booking_status_lookup on public.bookings (booking_status, payment_status, created_at desc);
create index slot_lookup on public.time_slots (court_id, slot_date, status);

create function public.is_admin()
returns boolean language sql stable security definer set search_path = public
as $$ select exists(select 1 from admin_profiles where user_id = auth.uid() and role = 'admin') $$;

-- Public customers can see only bookable courts and slots, never customer/booking data.
create view public.available_time_slots with (security_invoker = true) as
select s.id, s.court_id, s.slot_date, s.start_time, s.end_time
from public.time_slots s
join public.courts c on c.id = s.court_id
where s.status = 'Available' and c.status = 'Available' and s.slot_date >= current_date;

-- The only anonymous write path. It locks the selected slot before inserting.
create function public.create_public_booking(
  p_customer_nickname text,
  p_customer_phone text,
  p_court_id uuid,
  p_time_slot_id uuid,
  p_payment_method text
) returns jsonb
language plpgsql security definer set search_path = public
as $$
declare
  v_slot time_slots;
  v_court courts;
  v_booking bookings;
begin
  if char_length(trim(p_customer_nickname)) < 2 then raise exception 'Please enter a valid nickname'; end if;
  if p_customer_phone !~ '^\+?[0-9][0-9 -]{7,19}$' then raise exception 'Please enter a valid phone number'; end if;
  if p_payment_method not in ('Cash','GCash','Maya','Card') then raise exception 'Invalid payment method'; end if;

  select * into v_slot from time_slots where id = p_time_slot_id and court_id = p_court_id for update;
  if not found or v_slot.status <> 'Available' or v_slot.slot_date < current_date then
    raise exception 'This time slot is no longer available';
  end if;
  select * into v_court from courts where id = p_court_id and status = 'Available';
  if not found then raise exception 'This court is unavailable'; end if;

  insert into bookings(customer_nickname, customer_phone, court_id, time_slot_id,
    slot_date, start_time, end_time, total_price, payment_method)
  values(trim(p_customer_nickname), trim(p_customer_phone), p_court_id, p_time_slot_id,
    v_slot.slot_date, v_slot.start_time, v_slot.end_time, v_court.price_per_hour,
    p_payment_method::payment_method)
  returning * into v_booking;

  update time_slots set status = 'Pending' where id = p_time_slot_id;
  return jsonb_build_object('id',v_booking.id,'reference',v_booking.reference,
    'booking_status',v_booking.booking_status,'payment_status',v_booking.payment_status,
    'total_price',v_booking.total_price,'slot_date',v_booking.slot_date,
    'start_time',v_booking.start_time,'end_time',v_booking.end_time,
    'court_name',v_court.court_name,'location',v_court.location);
exception when unique_violation then
  raise exception 'This time slot is no longer available';
end $$;
grant execute on function public.create_public_booking(text,text,uuid,uuid,text) to anon, authenticated;

-- Admin-only state machine. Confirmation requires payment to be Paid.
create function public.admin_update_booking(p_booking_id uuid, p_action text)
returns public.bookings
language plpgsql security definer set search_path = public
as $$
declare v_booking bookings;
begin
  if not is_admin() then raise exception 'Admin access required'; end if;
  select * into v_booking from bookings where id = p_booking_id for update;
  if not found then raise exception 'Booking not found'; end if;

  if p_action = 'mark_paid' then
    update bookings set payment_status='Paid', updated_at=now() where id=p_booking_id returning * into v_booking;
  elsif p_action = 'reject_payment' then
    update bookings set payment_status='Rejected', updated_at=now() where id=p_booking_id returning * into v_booking;
  elsif p_action = 'confirm' then
    if v_booking.payment_status <> 'Paid' then raise exception 'Confirm payment before confirming the booking'; end if;
    update bookings set booking_status='Confirmed', updated_at=now() where id=p_booking_id returning * into v_booking;
    update time_slots set status='Booked' where id=v_booking.time_slot_id;
  elsif p_action = 'cancel' then
    update bookings set booking_status='Cancelled', updated_at=now() where id=p_booking_id returning * into v_booking;
    update time_slots set status='Available' where id=v_booking.time_slot_id;
  else raise exception 'Invalid booking action';
  end if;
  return v_booking;
end $$;
revoke all on function public.admin_update_booking(uuid,text) from public, anon;
grant execute on function public.admin_update_booking(uuid,text) to authenticated;

-- Customers can securely refresh only their own status using reference + phone.
create function public.get_public_booking_status(p_reference text,p_customer_phone text)
returns jsonb language plpgsql security definer set search_path=public as $$
declare v_booking bookings;
begin
 select * into v_booking from bookings where reference=upper(trim(p_reference)) and customer_phone=trim(p_customer_phone);
 if not found then raise exception 'Booking not found'; end if;
 return jsonb_build_object('reference',v_booking.reference,'booking_status',v_booking.booking_status,'payment_status',v_booking.payment_status,'updated_at',v_booking.updated_at);
end $$;
revoke all on function public.get_public_booking_status(text,text) from public;
grant execute on function public.get_public_booking_status(text,text) to anon, authenticated;
alter table public.admin_profiles enable row level security;
alter table public.courts enable row level security;
alter table public.time_slots enable row level security;
alter table public.bookings enable row level security;

create policy "Admins read own profile" on admin_profiles for select to authenticated using (user_id=auth.uid());
create policy "Public reads available courts" on courts for select using (status='Available' or is_admin());
create policy "Admins manage courts" on courts for all to authenticated using (is_admin()) with check (is_admin());
create policy "Public reads available slots" on time_slots for select using (status='Available' or is_admin());
create policy "Admins manage slots" on time_slots for all to authenticated using (is_admin()) with check (is_admin());
create policy "Admins read bookings" on bookings for select to authenticated using (is_admin());
-- Direct public inserts/updates/deletes are intentionally denied; public creation uses the validated function.

insert into courts(court_name,location,price_per_hour) values
('The Rally Court','Makati City',650),
('Greenline Pickle Hub','BGC, Taguig',550),
('Baseline Social Club','Pasig City',800);

insert into time_slots(court_id,slot_date,start_time,end_time)
select c.id,d::date,t::time,(t+interval '1 hour')::time
from courts c
cross join generate_series(current_date,current_date+13,interval '1 day') d
cross join generate_series(timestamp '2000-01-01 08:00',timestamp '2000-01-01 19:00',interval '1 hour') t;

insert into storage.buckets(id,name,public) values('court-images','court-images',true) on conflict do nothing;
drop policy if exists "court images public" on storage.objects;
drop policy if exists "admins upload court images" on storage.objects;
create policy "court images public" on storage.objects for select using(bucket_id='court-images');
create policy "admins upload court images" on storage.objects for insert to authenticated with check(bucket_id='court-images' and public.is_admin());

-- Realtime publication entries (safe when rerunning after this reset).
do $$ begin
  alter publication supabase_realtime add table public.bookings;
exception when duplicate_object then null; end $$;
do $$ begin
  alter publication supabase_realtime add table public.time_slots;
exception when duplicate_object then null; end $$;

-- After creating the owner in Authentication > Users, make that user an admin:
-- insert into public.admin_profiles(user_id,full_name)
-- select id,'Court Owner' from auth.users where email='owner@example.com';
