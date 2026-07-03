-- Run this once in Supabase SQL Editor. It does not delete or reset any data.
create or replace function public.get_public_booking_status(
  p_reference text,
  p_customer_phone text
) returns jsonb
language plpgsql security definer set search_path = public
as $$
declare v_booking bookings;
begin
  select * into v_booking
  from bookings
  where reference = upper(trim(p_reference))
    and customer_phone = trim(p_customer_phone);
  if not found then raise exception 'Booking not found'; end if;
  return jsonb_build_object(
    'reference', v_booking.reference,
    'booking_status', v_booking.booking_status,
    'payment_status', v_booking.payment_status,
    'updated_at', v_booking.updated_at
  );
end $$;
revoke all on function public.get_public_booking_status(text,text) from public;
grant execute on function public.get_public_booking_status(text,text) to anon, authenticated;
