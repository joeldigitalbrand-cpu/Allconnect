-- AllConnect initial schema. Run in Supabase SQL Editor.
create extension if not exists pgcrypto;
create type public.app_role as enum ('customer','seller','service_provider','delivery_partner','admin');
create type public.verification_status as enum ('pending','approved','rejected','expired');
create type public.listing_type as enum ('digital_product','physical_product','service');
create type public.order_status as enum ('pending','paid','accepted','in_progress','completed','cancelled','disputed','refunded');

create table public.profiles (
 id uuid primary key references auth.users(id) on delete cascade,
 full_name text not null,
 phone text,
 country_code char(2) not null default 'KE',
 preferred_currency char(3) not null default 'KES',
 preferred_language text not null default 'en',
 avatar_url text,
 created_at timestamptz not null default now(),
 updated_at timestamptz not null default now()
);
create table public.user_roles (
 user_id uuid not null references auth.users(id) on delete cascade,
 role public.app_role not null,
 created_at timestamptz not null default now(),
 primary key(user_id,role)
);
create table public.verifications (
 id uuid primary key default gen_random_uuid(),
 user_id uuid not null references auth.users(id) on delete cascade,
 role public.app_role not null check(role in ('seller','service_provider','delivery_partner')),
 document_path text not null,
 status public.verification_status not null default 'pending',
 reviewer_id uuid references auth.users(id),
 reviewed_at timestamptz,
 created_at timestamptz not null default now()
);
create table public.stores (
 id uuid primary key default gen_random_uuid(),
 owner_id uuid not null references auth.users(id),
 name text not null,
 description text,
 country_code char(2) not null default 'KE',
 city text,
 latitude double precision,
 longitude double precision,
 created_at timestamptz not null default now()
);
create table public.categories (
 id uuid primary key default gen_random_uuid(),
 name text not null,
 parent_id uuid references public.categories(id),
 category_type text not null check(category_type in ('service','digital_product','physical_product'))
);
create table public.listings (
 id uuid primary key default gen_random_uuid(),
 seller_id uuid not null references auth.users(id),
 store_id uuid references public.stores(id),
 category_id uuid references public.categories(id),
 title text not null,
 description text,
 listing_type public.listing_type not null,
 price_minor bigint not null check(price_minor >= 0),
 currency char(3) not null default 'KES',
 city text,
 is_active boolean not null default false,
 created_at timestamptz not null default now()
);
create table public.orders (
 id uuid primary key default gen_random_uuid(),
 order_number text not null unique,
 customer_id uuid not null references auth.users(id),
 status public.order_status not null default 'pending',
 currency char(3) not null default 'KES',
 subtotal_minor bigint not null default 0,
 delivery_fee_minor bigint not null default 0,
 total_minor bigint not null default 0,
 created_at timestamptz not null default now()
);
create table public.order_items (
 id uuid primary key default gen_random_uuid(),
 order_id uuid not null references public.orders(id),
 listing_id uuid not null references public.listings(id),
 seller_id uuid not null references auth.users(id),
 quantity integer not null default 1 check(quantity > 0),
 unit_price_minor bigint not null,
 commission_bps integer not null default 1000 check(commission_bps between 0 and 10000),
 commission_minor bigint not null default 0,
 seller_amount_minor bigint not null default 0
);
create table public.payments (
 id uuid primary key default gen_random_uuid(),
 order_id uuid not null references public.orders(id),
 provider text not null,
 provider_reference text unique,
 amount_minor bigint not null,
 currency char(3) not null,
 status text not null default 'pending',
 created_at timestamptz not null default now()
);
create table public.subscriptions (
 id uuid primary key default gen_random_uuid(),
 user_id uuid not null references auth.users(id),
 plan text not null,
 status text not null default 'pending',
 starts_at timestamptz,
 expires_at timestamptz,
 created_at timestamptz not null default now()
);
create table public.delivery_jobs (
 id uuid primary key default gen_random_uuid(),
 order_id uuid references public.orders(id),
 customer_id uuid not null references auth.users(id),
 delivery_partner_id uuid references auth.users(id),
 pickup_address text not null,
 destination_address text not null,
 fee_minor bigint not null default 0,
 status text not null default 'requested',
 created_at timestamptz not null default now()
);
create table public.reviews (
 id uuid primary key default gen_random_uuid(),
 order_id uuid not null references public.orders(id),
 reviewer_id uuid not null references auth.users(id),
 seller_id uuid not null references auth.users(id),
 rating integer not null check(rating between 1 and 5),
 comment text,
 created_at timestamptz not null default now(),
 unique(order_id,reviewer_id,seller_id)
);

-- New user profile and initial customer role. Additional roles must be granted through
-- a trusted server/admin process after the relevant verification is approved.
create or replace function public.handle_new_user()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
 insert into public.profiles(id,full_name,phone)
 values(new.id,coalesce(new.raw_user_meta_data->>'full_name','New member'),coalesce(new.phone,new.raw_user_meta_data->>'phone'));
 insert into public.user_roles(user_id,role) values(new.id,'customer');
 return new;
end; $$;
create trigger on_auth_user_created after insert on auth.users
for each row execute procedure public.handle_new_user();

alter table public.profiles enable row level security;
alter table public.user_roles enable row level security;
alter table public.verifications enable row level security;
alter table public.stores enable row level security;
alter table public.categories enable row level security;
alter table public.listings enable row level security;
alter table public.orders enable row level security;
alter table public.order_items enable row level security;
alter table public.payments enable row level security;
alter table public.subscriptions enable row level security;
alter table public.delivery_jobs enable row level security;
alter table public.reviews enable row level security;

create policy "users read own profile" on public.profiles for select to authenticated using(auth.uid()=id);
create policy "users update own profile" on public.profiles for update to authenticated using(auth.uid()=id) with check(auth.uid()=id);
create policy "users read own roles" on public.user_roles for select to authenticated using(auth.uid()=user_id);
create policy "users read own verification" on public.verifications for select to authenticated using(auth.uid()=user_id);
create policy "users submit own verification" on public.verifications for insert to authenticated with check(auth.uid()=user_id and role in ('seller','service_provider','delivery_partner'));
create policy "public read categories" on public.categories for select to anon,authenticated using(true);
create policy "public read active listings" on public.listings for select to anon,authenticated using(is_active=true or seller_id=auth.uid());
create policy "verified sellers create listings" on public.listings for insert to authenticated with check(seller_id=auth.uid() and exists(select 1 from public.verifications v where v.user_id=auth.uid() and v.role='seller' and v.status='approved'));
create policy "verified sellers update listings" on public.listings for update to authenticated using(seller_id=auth.uid()) with check(seller_id=auth.uid() and exists(select 1 from public.verifications v where v.user_id=auth.uid() and v.role='seller' and v.status='approved'));
create policy "public read stores" on public.stores for select to anon,authenticated using(true);
create policy "owners create stores" on public.stores for insert to authenticated with check(owner_id=auth.uid());
create policy "owners update stores" on public.stores for update to authenticated using(owner_id=auth.uid()) with check(owner_id=auth.uid());
create policy "customers read own orders" on public.orders for select to authenticated using(customer_id=auth.uid());
create policy "customers create own orders" on public.orders for insert to authenticated with check(customer_id=auth.uid());
create policy "users read own order items" on public.order_items for select to authenticated using(seller_id=auth.uid() or exists(select 1 from public.orders o where o.id=order_id and o.customer_id=auth.uid()));
create policy "users read own payments" on public.payments for select to authenticated using(exists(select 1 from public.orders o where o.id=order_id and o.customer_id=auth.uid()));
create policy "users read own subscriptions" on public.subscriptions for select to authenticated using(user_id=auth.uid());
create policy "delivery parties read jobs" on public.delivery_jobs for select to authenticated using(customer_id=auth.uid() or delivery_partner_id=auth.uid());
create policy "customers request deliveries" on public.delivery_jobs for insert to authenticated with check(customer_id=auth.uid());
create policy "reviews publicly readable" on public.reviews for select to anon,authenticated using(true);
create policy "customers create own reviews" on public.reviews for insert to authenticated with check(reviewer_id=auth.uid());

create index listings_seller_idx on public.listings(seller_id);
create index listings_category_idx on public.listings(category_id);
create index orders_customer_idx on public.orders(customer_id);
create index verifications_user_idx on public.verifications(user_id);
create index delivery_partner_idx on public.delivery_jobs(delivery_partner_id);
