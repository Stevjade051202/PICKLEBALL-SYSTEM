# BookMe

Responsive anonymous pickleball booking system built with Next.js, Tailwind CSS, and Supabase.

## Customer flow

Customers do not create accounts. They enter a nickname and phone number, select a court/date/live slot/payment method, and receive a Pending confirmation reference.

## Setup / migration

> `supabase/schema.sql` resets the previous BookMe tables and data.

1. Create a Supabase project.
2. Copy `.env.example` to `.env.local` and add the project URL and anon key.
3. Run the complete `supabase/schema.sql` in Supabase SQL Editor.
4. In Supabase **Authentication → Users**, create the court-owner email/password and auto-confirm it.
5. Promote that Auth user in SQL:

```sql
insert into public.admin_profiles(user_id, full_name)
select id, 'Court Owner'
from auth.users
where email = 'owner@example.com';
```

6. Run `npm install` and `npm run dev`.
7. Customers book at `/`; owners sign in at `/admin/login`.

## Security

RLS prevents anonymous users from reading, editing, or deleting bookings. Anonymous creation is available only through `create_public_booking`, a security-definer PostgreSQL function that validates input and locks the selected slot. A partial unique index provides an additional concurrency-safe double-booking guard. Only users listed in `admin_profiles` can read bookings or call `admin_update_booking`.
