create table public.members (
  user_id uuid primary key references auth.users (id) on delete cascade,
  created_at timestamptz not null default now()
);

create table public.units (
  id bigint generated always as identity primary key,
  name text not null unique check (btrim(name) <> '')
);

create table public.adjustment_reasons (
  id bigint generated always as identity primary key,
  name text not null unique check (btrim(name) <> ''),
  is_count boolean not null default false
);

create table public.materials (
  id bigint generated always as identity primary key,
  name text not null unique check (btrim(name) <> ''),
  unit_id bigint not null references public.units (id),
  min_qty numeric not null default 0 check (min_qty >= 0),
  is_active boolean not null default true
);

create table public.products (
  id bigint generated always as identity primary key,
  name text not null unique check (btrim(name) <> ''),
  sale_price numeric not null default 0 check (sale_price >= 0),
  is_active boolean not null default true
);

create table public.recipe_items (
  id bigint generated always as identity primary key,
  product_id bigint not null references public.products (id) on delete cascade,
  material_id bigint not null references public.materials (id),
  qty numeric not null check (qty > 0),
  yield_qty numeric not null check (yield_qty > 0),
  unique (product_id, material_id)
);

create table public.purchases (
  id bigint generated always as identity primary key,
  purchase_date date not null,
  material_id bigint not null references public.materials (id),
  qty numeric not null check (qty > 0),
  total numeric not null check (total >= 0),
  note text,
  created_at timestamptz not null default now()
);

create table public.productions (
  id bigint generated always as identity primary key,
  production_date date not null,
  product_id bigint not null references public.products (id),
  qty numeric not null check (qty > 0),
  note text,
  created_at timestamptz not null default now()
);

create table public.production_items (
  id bigint generated always as identity primary key,
  production_id bigint not null references public.productions (id) on delete cascade,
  material_id bigint not null references public.materials (id),
  planned_qty numeric not null default 0 check (planned_qty >= 0),
  qty numeric not null check (qty >= 0),
  cost numeric not null default 0,
  unique (production_id, material_id)
);

create table public.adjustments (
  id bigint generated always as identity primary key,
  adjustment_date date not null,
  material_id bigint references public.materials (id),
  product_id bigint references public.products (id),
  qty_change numeric not null check (qty_change <> 0),
  cost numeric not null default 0,
  reason_id bigint not null references public.adjustment_reasons (id),
  note text,
  created_at timestamptz not null default now(),
  check (num_nonnulls(material_id, product_id) = 1)
);

create table public.sales (
  id bigint generated always as identity primary key,
  sale_date date not null,
  product_id bigint not null references public.products (id),
  qty numeric not null check (qty > 0),
  price numeric not null check (price >= 0),
  total numeric generated always as (qty * price) stored,
  cost numeric not null default 0,
  note text,
  created_at timestamptz not null default now()
);

create index on public.recipe_items (material_id);
create index on public.purchases (material_id, purchase_date);
create index on public.purchases (purchase_date);
create index on public.productions (product_id, production_date);
create index on public.productions (production_date);
create index on public.production_items (material_id);
create index on public.adjustments (material_id, adjustment_date);
create index on public.adjustments (product_id, adjustment_date);
create index on public.sales (product_id, sale_date);
create index on public.sales (sale_date);


create function public.recalc_product(p_product bigint)
returns void
language plpgsql
set search_path = ''
as $$
declare
  r record;
  v_qty numeric := 0;
  v_value numeric := 0;
  v_avg numeric := 0;
  v_cost numeric;
begin
  if p_product is null then
    return;
  end if;

  perform pg_advisory_xact_lock(2, p_product::int);

  select coalesce(sum(i.cost), 0) / p.qty into v_avg
  from public.productions p
  left join public.production_items i on i.production_id = p.id
  where p.product_id = p_product
  group by p.id
  order by p.production_date, p.id
  limit 1;

  v_avg := coalesce(v_avg, 0);

  for r in
    select 'in' as kind, 1 as seq, p.id, p.production_date as d, p.qty,
           coalesce((select sum(i.cost) from public.production_items i where i.production_id = p.id), 0) as amount
    from public.productions p
    where p.product_id = p_product
    union all
    select 'adjust', 2, a.id, a.adjustment_date, a.qty_change, a.cost
    from public.adjustments a
    where a.product_id = p_product
    union all
    select 'sale', 3, s.id, s.sale_date, s.qty, s.cost
    from public.sales s
    where s.product_id = p_product
    order by d, seq, id
  loop
    if r.kind = 'in' then
      if v_qty <= 0 then
        v_avg := r.amount / r.qty;
        v_qty := v_qty + r.qty;
        v_value := v_qty * v_avg;
      else
        v_qty := v_qty + r.qty;
        v_value := v_value + r.amount;
        v_avg := v_value / v_qty;
      end if;
    elsif r.kind = 'adjust' then
      v_cost := round(-r.qty * v_avg, 6);
      v_qty := v_qty + r.qty;
      v_value := v_value - v_cost;
      if v_cost is distinct from r.amount then
        update public.adjustments set cost = v_cost where id = r.id;
      end if;
    else
      v_cost := round(r.qty * v_avg, 6);
      v_qty := v_qty - r.qty;
      v_value := v_value - v_cost;
      if v_cost is distinct from r.amount then
        update public.sales set cost = v_cost where id = r.id;
      end if;
    end if;
  end loop;
end;
$$;


create function public.recalc_material(p_material bigint)
returns void
language plpgsql
set search_path = ''
as $$
declare
  r record;
  v_qty numeric := 0;
  v_value numeric := 0;
  v_avg numeric := 0;
  v_cost numeric;
  v_products bigint[] := '{}';
  v_product bigint;
begin
  if p_material is null then
    return;
  end if;

  perform pg_advisory_xact_lock(1, p_material::int);

  select total / qty into v_avg
  from public.purchases
  where material_id = p_material
  order by purchase_date, id
  limit 1;

  v_avg := coalesce(v_avg, 0);

  for r in
    select 'in' as kind, 1 as seq, p.id, p.purchase_date as d, p.qty, p.total as amount, null::bigint as product_id
    from public.purchases p
    where p.material_id = p_material
    union all
    select 'adjust', 2, a.id, a.adjustment_date, a.qty_change, a.cost, null
    from public.adjustments a
    where a.material_id = p_material
    union all
    select 'use', 3, i.id, h.production_date, i.qty, i.cost, h.product_id
    from public.production_items i
    join public.productions h on h.id = i.production_id
    where i.material_id = p_material
    order by d, seq, id
  loop
    if r.kind = 'in' then
      if v_qty <= 0 then
        v_avg := r.amount / r.qty;
        v_qty := v_qty + r.qty;
        v_value := v_qty * v_avg;
      else
        v_qty := v_qty + r.qty;
        v_value := v_value + r.amount;
        v_avg := v_value / v_qty;
      end if;
    elsif r.kind = 'adjust' then
      v_cost := round(-r.qty * v_avg, 6);
      v_qty := v_qty + r.qty;
      v_value := v_value - v_cost;
      if v_cost is distinct from r.amount then
        update public.adjustments set cost = v_cost where id = r.id;
      end if;
    else
      v_cost := round(r.qty * v_avg, 6);
      v_qty := v_qty - r.qty;
      v_value := v_value - v_cost;
      if v_cost is distinct from r.amount then
        update public.production_items set cost = v_cost where id = r.id;
        v_products := array_append(v_products, r.product_id);
      end if;
    end if;
  end loop;

  for v_product in select distinct x from unnest(v_products) as x order by x
  loop
    perform public.recalc_product(v_product);
  end loop;
end;
$$;


create function public.on_material_movement()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  if tg_op <> 'INSERT' then
    perform public.recalc_material(old.material_id);
  end if;
  if tg_op <> 'DELETE' then
    perform public.recalc_material(new.material_id);
  end if;
  return null;
end;
$$;

create function public.on_product_movement()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  if tg_op <> 'INSERT' then
    perform public.recalc_product(old.product_id);
  end if;
  if tg_op <> 'DELETE' then
    perform public.recalc_product(new.product_id);
  end if;
  return null;
end;
$$;

create function public.on_production_date_change()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  perform public.recalc_material(i.material_id)
  from public.production_items i
  where i.production_id = new.id;
  return null;
end;
$$;

create trigger purchases_recalc
after insert or delete or update of purchase_date, material_id, qty, total on public.purchases
for each row execute function public.on_material_movement();

create trigger production_items_recalc
after insert or delete or update of material_id, qty on public.production_items
for each row execute function public.on_material_movement();

create trigger productions_recalc
after insert or delete or update of production_date, product_id, qty on public.productions
for each row execute function public.on_product_movement();

create trigger productions_date_recalc
after update of production_date on public.productions
for each row execute function public.on_production_date_change();

create trigger sales_recalc
after insert or delete or update of sale_date, product_id, qty on public.sales
for each row execute function public.on_product_movement();

create trigger adjustments_material_recalc
after insert or delete or update of adjustment_date, material_id, qty_change on public.adjustments
for each row execute function public.on_material_movement();

create trigger adjustments_product_recalc
after insert or delete or update of adjustment_date, product_id, qty_change on public.adjustments
for each row execute function public.on_product_movement();


create function public.save_production(
  p_id bigint,
  p_date date,
  p_product bigint,
  p_qty numeric,
  p_note text default null,
  p_items jsonb default null
)
returns bigint
language plpgsql
set search_path = ''
as $$
declare
  v_id bigint := p_id;
begin
  if p_items is null and not exists (select 1 from public.recipe_items where product_id = p_product) then
    raise exception 'recipe_missing';
  end if;

  if v_id is null then
    insert into public.productions (production_date, product_id, qty, note)
    values (p_date, p_product, p_qty, nullif(btrim(p_note), ''))
    returning id into v_id;
  else
    delete from public.production_items where production_id = v_id;
    update public.productions
    set production_date = p_date, product_id = p_product, qty = p_qty, note = nullif(btrim(p_note), '')
    where id = v_id;
    if not found then
      raise exception 'production_missing';
    end if;
  end if;

  if p_items is null then
    insert into public.production_items (production_id, material_id, planned_qty, qty)
    select v_id, r.material_id, round(r.qty / r.yield_qty * p_qty, 6), round(r.qty / r.yield_qty * p_qty, 6)
    from public.recipe_items r
    where r.product_id = p_product;
  else
    insert into public.production_items (production_id, material_id, planned_qty, qty)
    select v_id, x.material_id, x.planned_qty, x.qty
    from jsonb_to_recordset(p_items) as x (material_id bigint, planned_qty numeric, qty numeric);
  end if;

  return v_id;
end;
$$;


create function public.save_product(
  p_id bigint,
  p_name text,
  p_price numeric,
  p_active boolean,
  p_items jsonb
)
returns bigint
language plpgsql
set search_path = ''
as $$
declare
  v_id bigint := p_id;
begin
  if v_id is null then
    insert into public.products (name, sale_price, is_active)
    values (btrim(p_name), p_price, p_active)
    returning id into v_id;
  else
    update public.products
    set name = btrim(p_name), sale_price = p_price, is_active = p_active
    where id = v_id;
    if not found then
      raise exception 'product_missing';
    end if;
  end if;

  delete from public.recipe_items where product_id = v_id;

  insert into public.recipe_items (product_id, material_id, qty, yield_qty)
  select v_id, x.material_id, x.qty, x.yield_qty
  from jsonb_to_recordset(coalesce(p_items, '[]'::jsonb)) as x (material_id bigint, qty numeric, yield_qty numeric);

  return v_id;
end;
$$;


create view public.material_stock
with (security_invoker = true) as
select m.id,
       m.name,
       u.name as unit,
       m.min_qty,
       m.is_active,
       coalesce(b.qty, 0) as bought_qty,
       coalesce(b.total, 0) as bought_value,
       coalesce(c.qty, 0) as used_qty,
       coalesce(c.cost, 0) as used_value,
       coalesce(a.qty, 0) as adjusted_qty,
       coalesce(a.cost, 0) as adjusted_value,
       coalesce(b.qty, 0) - coalesce(c.qty, 0) + coalesce(a.qty, 0) as balance_qty,
       coalesce(b.total, 0) - coalesce(c.cost, 0) - coalesce(a.cost, 0) as balance_value,
       coalesce(l.price, 0) as last_price
from public.materials m
join public.units u on u.id = m.unit_id
left join (
  select material_id, sum(qty) as qty, sum(total) as total from public.purchases group by material_id
) b on b.material_id = m.id
left join (
  select material_id, sum(qty) as qty, sum(cost) as cost from public.production_items group by material_id
) c on c.material_id = m.id
left join (
  select material_id, sum(qty_change) as qty, sum(cost) as cost
  from public.adjustments where material_id is not null group by material_id
) a on a.material_id = m.id
left join lateral (
  select p.total / p.qty as price from public.purchases p
  where p.material_id = m.id
  order by p.purchase_date desc, p.id desc
  limit 1
) l on true;

create view public.product_stock
with (security_invoker = true) as
select p.id,
       p.name,
       p.sale_price,
       p.is_active,
       coalesce(d.qty, 0) as produced_qty,
       coalesce(d.cost, 0) as produced_value,
       coalesce(s.qty, 0) as sold_qty,
       coalesce(s.cost, 0) as sold_cost,
       coalesce(a.qty, 0) as adjusted_qty,
       coalesce(a.cost, 0) as adjusted_value,
       coalesce(d.qty, 0) - coalesce(s.qty, 0) + coalesce(a.qty, 0) as balance_qty,
       coalesce(d.cost, 0) - coalesce(s.cost, 0) - coalesce(a.cost, 0) as balance_value,
       exists (select 1 from public.recipe_items r where r.product_id = p.id) as has_recipe
from public.products p
left join (
  select h.product_id, sum(h.qty) as qty, sum(i.cost) as cost
  from public.productions h
  left join (
    select production_id, sum(cost) as cost from public.production_items group by production_id
  ) i on i.production_id = h.id
  group by h.product_id
) d on d.product_id = p.id
left join (
  select product_id, sum(qty) as qty, sum(cost) as cost from public.sales group by product_id
) s on s.product_id = p.id
left join (
  select product_id, sum(qty_change) as qty, sum(cost) as cost
  from public.adjustments where product_id is not null group by product_id
) a on a.product_id = p.id;


create function public.report_products(p_from date, p_to date)
returns table (product_id bigint, name text, produced_qty numeric, sold_qty numeric, sales_value numeric, sales_cost numeric, profit numeric)
language sql
stable
set search_path = ''
as $$
  select p.id, p.name,
         coalesce(d.qty, 0), coalesce(s.qty, 0), coalesce(s.total, 0), coalesce(s.cost, 0),
         coalesce(s.total, 0) - coalesce(s.cost, 0)
  from public.products p
  left join (
    select h.product_id, sum(h.qty) as qty from public.productions h
    where h.production_date between p_from and p_to group by h.product_id
  ) d on d.product_id = p.id
  left join (
    select x.product_id, sum(x.qty) as qty, sum(x.total) as total, sum(x.cost) as cost from public.sales x
    where x.sale_date between p_from and p_to group by x.product_id
  ) s on s.product_id = p.id
  where d.qty is not null or s.qty is not null
  order by coalesce(s.total, 0) desc, p.name;
$$;

create function public.report_materials(p_from date, p_to date)
returns table (material_id bigint, name text, unit text, bought_qty numeric, bought_value numeric, used_qty numeric, used_value numeric)
language sql
stable
set search_path = ''
as $$
  select m.id, m.name, u.name,
         coalesce(b.qty, 0), coalesce(b.total, 0), coalesce(c.qty, 0), coalesce(c.cost, 0)
  from public.materials m
  join public.units u on u.id = m.unit_id
  left join (
    select x.material_id, sum(x.qty) as qty, sum(x.total) as total from public.purchases x
    where x.purchase_date between p_from and p_to group by x.material_id
  ) b on b.material_id = m.id
  left join (
    select i.material_id, sum(i.qty) as qty, sum(i.cost) as cost
    from public.production_items i
    join public.productions h on h.id = i.production_id
    where h.production_date between p_from and p_to group by i.material_id
  ) c on c.material_id = m.id
  where b.qty is not null or c.qty is not null
  order by coalesce(b.total, 0) desc, m.name;
$$;

create function public.report_losses(p_from date, p_to date)
returns numeric
language sql
stable
set search_path = ''
as $$
  select coalesce(sum(cost), 0) from public.adjustments where adjustment_date between p_from and p_to;
$$;


create function public.is_member()
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (select 1 from public.members where user_id = (select auth.uid()));
$$;

do $$
declare
  t text;
begin
  foreach t in array array['units', 'adjustment_reasons', 'materials', 'products', 'recipe_items',
                           'purchases', 'productions', 'production_items', 'adjustments', 'sales']
  loop
    execute format('alter table public.%I enable row level security', t);
    execute format('create policy members_only on public.%I for all to authenticated using ((select public.is_member())) with check ((select public.is_member()))', t);
  end loop;
end;
$$;

alter table public.members enable row level security;
create policy own_row on public.members for select to authenticated using (user_id = (select auth.uid()));

revoke all on all tables in schema public from anon, authenticated;
revoke execute on all functions in schema public from public, anon;

grant usage on schema public to authenticated;
grant select, insert, update, delete on
  public.units, public.adjustment_reasons, public.materials, public.products, public.recipe_items,
  public.purchases, public.productions, public.production_items, public.adjustments, public.sales
  to authenticated;
grant select on public.members, public.material_stock, public.product_stock to authenticated;
grant execute on function
  public.is_member(),
  public.recalc_material(bigint),
  public.recalc_product(bigint),
  public.save_production(bigint, date, bigint, numeric, text, jsonb),
  public.save_product(bigint, text, numeric, boolean, jsonb),
  public.report_products(date, date),
  public.report_materials(date, date),
  public.report_losses(date, date)
  to authenticated;

insert into public.units (name) values ('كيلو'), ('لتر'), ('عدد');
insert into public.adjustment_reasons (name, is_count) values ('فرق جرد', true), ('تالف', false), ('استخدام شخصي', false);
