-- Supabase PostgreSQL Schema for Sunmi V2 Pro POS & Future Owner App
-- Run this in your Supabase SQL Editor to enable cloud sync.

create table if not exists public.categories (
  id uuid primary key,
  name text not null,
  sort_order integer not null default 0,
  is_active boolean not null default true,
  updated_at timestamptz not null default now()
);

create table if not exists public.menu_items (
  id uuid primary key,
  category_id uuid not null references public.categories(id) on delete cascade,
  name text not null,
  base_price_pkr integer not null,
  is_available boolean not null default true,
  track_inventory boolean not null default false,
  stock_qty integer,
  updated_at timestamptz not null default now()
);

create table if not exists public.item_variants (
  id uuid primary key,
  menu_item_id uuid not null references public.menu_items(id) on delete cascade,
  name text not null,
  price_pkr integer not null,
  updated_at timestamptz not null default now()
);

create table if not exists public.customers (
  id uuid primary key,
  name text not null,
  phone text not null default '',
  credit_balance_pkr integer not null default 0,
  notes text not null default '',
  updated_at timestamptz not null default now()
);

create table if not exists public.orders (
  id uuid primary key,
  daily_order_no integer not null,
  order_type text not null check (order_type in ('dine_in', 'takeaway', 'delivery')),
  status text not null check (status in ('parked', 'completed', 'voided')),
  subtotal_pkr integer not null,
  discount_pkr integer not null default 0,
  tax_pkr integer not null default 0,
  total_pkr integer not null,
  customer_id uuid references public.customers(id) on delete set null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table if not exists public.order_items (
  id uuid primary key,
  order_id uuid not null references public.orders(id) on delete cascade,
  menu_item_id uuid not null,
  item_name text not null,
  variant_name text,
  unit_price_pkr integer not null,
  qty integer not null,
  line_total_pkr integer not null
);

create table if not exists public.payments (
  id uuid primary key,
  order_id uuid not null references public.orders(id) on delete cascade,
  method text not null check (method in ('cash', 'digital', 'credit')),
  digital_channel text,
  amount_pkr integer not null,
  created_at timestamptz not null default now()
);

create table if not exists public.credit_ledger (
  id uuid primary key,
  customer_id uuid not null references public.customers(id) on delete cascade,
  order_id uuid references public.orders(id) on delete set null,
  entry_type text not null check (entry_type in ('charge', 'payment', 'void_reversal')),
  amount_pkr integer not null,
  balance_after_pkr integer not null,
  note text not null default '',
  created_at timestamptz not null default now()
);

create index if not exists idx_orders_created_at on public.orders(created_at desc);
create index if not exists idx_credit_ledger_customer on public.credit_ledger(customer_id, created_at desc);
