alter table public.members add column if not exists display_name text;
alter table public.members add column if not exists is_admin boolean not null default false;
alter table public.members add column if not exists is_active boolean not null default true;
alter table public.members add column if not exists can_see_costs boolean not null default false;

create table if not exists public.member_permissions (
  user_id uuid not null references public.members (user_id) on delete cascade,
  screen text not null check (screen in ('home', 'purchases', 'production', 'sales', 'stock',
                                         'reports', 'products', 'materials', 'adjustments')),
  can_view boolean not null default false,
  can_add boolean not null default false,
  can_edit boolean not null default false,
  can_delete boolean not null default false,
  primary key (user_id, screen),
  check (can_view or not (can_add or can_edit or can_delete))
);

alter table public.member_permissions enable row level security;
revoke all on public.member_permissions from anon, authenticated;

update public.members
set is_admin = true
where user_id = (
    select m.user_id
    from public.members m
    join auth.users u on u.id = m.user_id
    order by u.created_at, u.id
    limit 1
  )
  and not exists (select 1 from public.members where is_admin);


create or replace function public.activate_new_user()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  insert into public.members (user_id) values (new.id) on conflict do nothing;
  return new;
end;
$$;

drop trigger if exists activate_new_user on auth.users;

create trigger activate_new_user
after insert on auth.users
for each row execute function public.activate_new_user();


create or replace function public.is_member()
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1 from public.members where user_id = (select auth.uid()) and is_active
  );
$$;

create or replace function public.is_admin()
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1 from public.members where user_id = (select auth.uid()) and is_active and is_admin
  );
$$;

create or replace function public.sees_costs()
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1 from public.members
    where user_id = (select auth.uid()) and is_active and (is_admin or can_see_costs)
  );
$$;

create or replace function public.allowed(p_screen text, p_action text default 'view')
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1
    from public.members m
    left join public.member_permissions p on p.user_id = m.user_id and p.screen = p_screen
    where m.user_id = (select auth.uid())
      and m.is_active
      and (
        m.is_admin
        or case p_action
             when 'view' then p.can_view
             when 'add' then p.can_add
             when 'edit' then p.can_edit
             when 'delete' then p.can_delete
             else false
           end
      )
  );
$$;

create or replace function public.require_permission(p_screen text, p_action text)
returns void
language plpgsql
stable
set search_path = ''
as $$
begin
  if not public.allowed(p_screen, p_action) then
    raise exception 'not_allowed' using errcode = '42501';
  end if;
end;
$$;


alter function public.recalc_product(bigint) security definer;
alter function public.recalc_material(bigint) security definer;
alter function public.on_material_movement() security definer;
alter function public.on_product_movement() security definer;
alter function public.on_production_date_change() security definer;


create or replace function public.save_production(
  p_id bigint,
  p_date date,
  p_product bigint,
  p_qty numeric,
  p_note text default null,
  p_items jsonb default null
)
returns bigint
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_id bigint := p_id;
begin
  perform public.require_permission('production', case when p_id is null then 'add' else 'edit' end);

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

create or replace function public.save_product(
  p_id bigint,
  p_name text,
  p_price numeric,
  p_active boolean,
  p_items jsonb
)
returns bigint
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_id bigint := p_id;
begin
  perform public.require_permission('products', case when p_id is null then 'add' else 'edit' end);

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


drop view if exists public.material_stock;
drop view if exists public.product_stock;
drop view if exists public.purchase_list;
drop view if exists public.production_list;
drop view if exists public.sale_list;
drop view if exists public.adjustment_list;

create view public.material_stock
with (security_barrier = true) as
select m.id,
       m.name,
       u.name as unit,
       m.min_qty,
       m.is_active,
       coalesce(b.qty, 0) as bought_qty,
       case when x.costs then coalesce(b.total, 0) end as bought_value,
       coalesce(c.qty, 0) as used_qty,
       case when x.costs then coalesce(c.cost, 0) end as used_value,
       coalesce(a.qty, 0) as adjusted_qty,
       case when x.costs then coalesce(a.cost, 0) end as adjusted_value,
       coalesce(b.qty, 0) - coalesce(c.qty, 0) + coalesce(a.qty, 0) as balance_qty,
       case when x.costs then coalesce(b.total, 0) - coalesce(c.cost, 0) - coalesce(a.cost, 0) end as balance_value,
       case when x.prices then coalesce(l.price, 0) end as last_price
from public.materials m
join public.units u on u.id = m.unit_id
cross join (
  select public.sees_costs() as costs,
         public.sees_costs() or public.allowed('purchases') as prices,
         public.allowed('home') or public.allowed('stock') or public.allowed('materials')
           or public.allowed('purchases', 'add') or public.allowed('purchases', 'edit')
           or public.allowed('production', 'add') or public.allowed('production', 'edit')
           or public.allowed('products', 'add') or public.allowed('products', 'edit')
           or public.allowed('adjustments', 'add') as visible
) x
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
) l on true
where x.visible;

create view public.product_stock
with (security_barrier = true) as
select p.id,
       p.name,
       p.sale_price,
       p.is_active,
       coalesce(d.qty, 0) as produced_qty,
       case when x.costs then coalesce(d.cost, 0) end as produced_value,
       coalesce(s.qty, 0) as sold_qty,
       case when x.costs then coalesce(s.cost, 0) end as sold_cost,
       coalesce(a.qty, 0) as adjusted_qty,
       case when x.costs then coalesce(a.cost, 0) end as adjusted_value,
       coalesce(d.qty, 0) - coalesce(s.qty, 0) + coalesce(a.qty, 0) as balance_qty,
       case when x.costs then coalesce(d.cost, 0) - coalesce(s.cost, 0) - coalesce(a.cost, 0) end as balance_value,
       exists (select 1 from public.recipe_items r where r.product_id = p.id) as has_recipe
from public.products p
cross join (
  select public.sees_costs() as costs,
         public.allowed('home') or public.allowed('stock') or public.allowed('products')
           or public.allowed('sales', 'add') or public.allowed('sales', 'edit')
           or public.allowed('production', 'add') or public.allowed('production', 'edit')
           or public.allowed('adjustments', 'add') as visible
) x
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
) a on a.product_id = p.id
where x.visible;

create view public.purchase_list
with (security_barrier = true) as
select p.id, p.purchase_date, p.material_id, m.name as material_name, u.name as unit, p.qty, p.total, p.note
from public.purchases p
join public.materials m on m.id = p.material_id
join public.units u on u.id = m.unit_id
where (select public.allowed('purchases'));

create view public.production_list
with (security_barrier = true) as
select h.id, h.production_date, h.product_id, p.name as product_name, h.qty, h.note,
       coalesce((
         select jsonb_agg(jsonb_build_object(
                  'material_id', i.material_id,
                  'planned_qty', i.planned_qty,
                  'qty', i.qty,
                  'cost', case when x.costs then i.cost end
                ) order by i.id)
         from public.production_items i
         where i.production_id = h.id
       ), '[]'::jsonb) as items
from public.productions h
join public.products p on p.id = h.product_id
cross join (select public.sees_costs() as costs) x
where (select public.allowed('production'));

create view public.sale_list
with (security_barrier = true) as
select s.id, s.sale_date, s.product_id, p.name as product_name, s.qty, s.price, s.total,
       case when x.costs then s.cost end as cost, s.note
from public.sales s
join public.products p on p.id = s.product_id
cross join (select public.sees_costs() as costs) x
where (select public.allowed('sales'));

create view public.adjustment_list
with (security_barrier = true) as
select a.id, a.adjustment_date, a.material_id is not null as is_material,
       coalesce(m.name, p.name) as item_name, r.name as reason, a.qty_change,
       case when x.costs then a.cost end as cost, a.note
from public.adjustments a
join public.adjustment_reasons r on r.id = a.reason_id
left join public.materials m on m.id = a.material_id
left join public.products p on p.id = a.product_id
cross join (select public.sees_costs() as costs) x
where (select public.allowed('adjustments'));


create or replace function public.report_products(p_from date, p_to date)
returns table (product_id bigint, name text, produced_qty numeric, sold_qty numeric, sales_value numeric, sales_cost numeric, profit numeric)
language sql
stable
security definer
set search_path = ''
as $$
  select p.id, p.name,
         coalesce(d.qty, 0), coalesce(s.qty, 0), coalesce(s.total, 0),
         case when x.costs then coalesce(s.cost, 0) end,
         case when x.costs then coalesce(s.total, 0) - coalesce(s.cost, 0) end
  from public.products p
  cross join (select public.sees_costs() as costs) x
  left join (
    select h.product_id, sum(h.qty) as qty from public.productions h
    where h.production_date between p_from and p_to group by h.product_id
  ) d on d.product_id = p.id
  left join (
    select l.product_id, sum(l.qty) as qty, sum(l.total) as total, sum(l.cost) as cost from public.sales l
    where l.sale_date between p_from and p_to group by l.product_id
  ) s on s.product_id = p.id
  where (d.qty is not null or s.qty is not null)
    and (select public.allowed('home') or public.allowed('reports'))
  order by coalesce(s.total, 0) desc, p.name;
$$;

create or replace function public.report_materials(p_from date, p_to date)
returns table (material_id bigint, name text, unit text, bought_qty numeric, bought_value numeric, used_qty numeric, used_value numeric)
language sql
stable
security definer
set search_path = ''
as $$
  select m.id, m.name, u.name,
         coalesce(b.qty, 0), case when x.costs then coalesce(b.total, 0) end,
         coalesce(c.qty, 0), case when x.costs then coalesce(c.cost, 0) end
  from public.materials m
  join public.units u on u.id = m.unit_id
  cross join (select public.sees_costs() as costs) x
  left join (
    select l.material_id, sum(l.qty) as qty, sum(l.total) as total from public.purchases l
    where l.purchase_date between p_from and p_to group by l.material_id
  ) b on b.material_id = m.id
  left join (
    select i.material_id, sum(i.qty) as qty, sum(i.cost) as cost
    from public.production_items i
    join public.productions h on h.id = i.production_id
    where h.production_date between p_from and p_to group by i.material_id
  ) c on c.material_id = m.id
  where (b.qty is not null or c.qty is not null)
    and (select public.allowed('home') or public.allowed('reports'))
  order by m.name;
$$;

create or replace function public.report_losses(p_from date, p_to date)
returns numeric
language sql
stable
security definer
set search_path = ''
as $$
  select coalesce(sum(cost), 0)
  from public.adjustments
  where adjustment_date between p_from and p_to
    and (select public.sees_costs() and (public.allowed('home') or public.allowed('reports')));
$$;

create or replace function public.report_days(p_from date, p_to date)
returns table (day date, sales numeric, cost numeric)
language sql
stable
security definer
set search_path = ''
as $$
  select l.sale_date, sum(l.total), case when x.costs then sum(l.cost) end
  from public.sales l
  cross join (select public.sees_costs() as costs) x
  where l.sale_date between p_from and p_to
    and (select public.allowed('home') or public.allowed('reports'))
  group by l.sale_date, x.costs
  order by l.sale_date;
$$;


create or replace function public.my_access()
returns jsonb
language sql
stable
security definer
set search_path = ''
as $$
  select jsonb_build_object(
    'name', m.display_name,
    'is_admin', m.is_admin,
    'can_see_costs', m.is_admin or m.can_see_costs,
    'permissions', coalesce((
      select jsonb_object_agg(p.screen, jsonb_build_object(
               'view', p.can_view, 'add', p.can_add, 'edit', p.can_edit, 'delete', p.can_delete))
      from public.member_permissions p
      where p.user_id = m.user_id
    ), '{}'::jsonb)
  )
  from public.members m
  where m.user_id = (select auth.uid()) and m.is_active;
$$;

create or replace function public.list_users()
returns table (
  user_id uuid, email text, display_name text, is_admin boolean, is_active boolean,
  can_see_costs boolean, last_sign_in_at timestamptz, permissions jsonb
)
language plpgsql
stable
security definer
set search_path = ''
as $$
begin
  if not public.is_admin() then
    raise exception 'not_allowed' using errcode = '42501';
  end if;

  return query
  select m.user_id, u.email::text, m.display_name, m.is_admin, m.is_active, m.can_see_costs, u.last_sign_in_at,
         coalesce((
           select jsonb_object_agg(p.screen, jsonb_build_object(
                    'view', p.can_view, 'add', p.can_add, 'edit', p.can_edit, 'delete', p.can_delete))
           from public.member_permissions p
           where p.user_id = m.user_id
         ), '{}'::jsonb)
  from public.members m
  join auth.users u on u.id = m.user_id
  order by m.is_admin desc, u.created_at;
end;
$$;

create or replace function public.save_user(
  p_user uuid,
  p_name text,
  p_admin boolean,
  p_active boolean,
  p_costs boolean,
  p_permissions jsonb
)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  if not public.is_admin() then
    raise exception 'not_allowed' using errcode = '42501';
  end if;

  if p_user = (select auth.uid()) and not (p_admin and p_active) then
    raise exception 'self_lock';
  end if;

  update public.members
  set display_name = nullif(btrim(p_name), ''), is_admin = p_admin, is_active = p_active, can_see_costs = p_costs
  where user_id = p_user;
  if not found then
    raise exception 'user_missing';
  end if;

  delete from public.member_permissions where user_id = p_user;

  insert into public.member_permissions (user_id, screen, can_view, can_add, can_edit, can_delete)
  select p_user, e.key,
         coalesce((e.value ->> 'view')::boolean, false),
         coalesce((e.value ->> 'add')::boolean, false),
         coalesce((e.value ->> 'edit')::boolean, false),
         coalesce((e.value ->> 'delete')::boolean, false)
  from jsonb_each(coalesce(p_permissions, '{}'::jsonb)) e;
end;
$$;


do $$
declare
  r record;
begin
  for r in
    select tablename, policyname from pg_policies
    where schemaname = 'public'
      and tablename in ('units', 'adjustment_reasons', 'materials', 'products', 'recipe_items', 'purchases',
                        'productions', 'production_items', 'adjustments', 'sales')
  loop
    execute format('drop policy %I on public.%I', r.policyname, r.tablename);
  end loop;

  for r in
    select * from (values
      ('purchases', 'purchases'), ('sales', 'sales'), ('adjustments', 'adjustments'),
      ('productions', 'production'), ('products', 'products'), ('materials', 'materials')
    ) as v (tbl, screen)
  loop
    execute format('create policy can_view on public.%I for select to authenticated using ((select public.allowed(%L, ''view'')))', r.tbl, r.screen);
    execute format('create policy can_delete on public.%I for delete to authenticated using ((select public.allowed(%L, ''delete'')))', r.tbl, r.screen);
    if r.tbl in ('purchases', 'sales', 'adjustments', 'materials') then
      execute format('create policy can_add on public.%I for insert to authenticated with check ((select public.allowed(%L, ''add'')))', r.tbl, r.screen);
    end if;
    if r.tbl in ('purchases', 'sales', 'materials') then
      execute format('create policy can_edit on public.%I for update to authenticated using ((select public.allowed(%L, ''edit''))) with check ((select public.allowed(%L, ''edit'')))', r.tbl, r.screen, r.screen);
    end if;
  end loop;
end;
$$;

create policy can_view on public.units for select to authenticated using ((select public.is_member()));
create policy can_add on public.units for insert to authenticated
with check ((select public.allowed('materials', 'add') or public.allowed('materials', 'edit')));
create policy can_view on public.adjustment_reasons for select to authenticated using ((select public.is_member()));
create policy can_view on public.recipe_items for select to authenticated
using ((select public.allowed('products') or public.allowed('production', 'add') or public.allowed('production', 'edit')));


revoke all on all tables in schema public from anon, authenticated;
revoke execute on all functions in schema public from public, anon, authenticated;

grant select on public.units, public.adjustment_reasons, public.recipe_items to authenticated;
grant insert (name) on public.units to authenticated;

grant select (id), delete on
  public.purchases, public.sales, public.adjustments, public.productions, public.products, public.materials
  to authenticated;
grant insert (purchase_date, material_id, qty, total, note), update (purchase_date, material_id, qty, total, note)
  on public.purchases to authenticated;
grant insert (sale_date, product_id, qty, price, note), update (sale_date, product_id, qty, price, note)
  on public.sales to authenticated;
grant insert (name, unit_id, min_qty, is_active), update (name, unit_id, min_qty, is_active)
  on public.materials to authenticated;
grant insert (adjustment_date, material_id, product_id, qty_change, reason_id, note)
  on public.adjustments to authenticated;

grant select on public.material_stock, public.product_stock, public.purchase_list, public.production_list,
  public.sale_list, public.adjustment_list to authenticated;

grant execute on function
  public.is_member(),
  public.is_admin(),
  public.sees_costs(),
  public.allowed(text, text),
  public.save_production(bigint, date, bigint, numeric, text, jsonb),
  public.save_product(bigint, text, numeric, boolean, jsonb),
  public.report_products(date, date),
  public.report_materials(date, date),
  public.report_losses(date, date),
  public.report_days(date, date),
  public.my_access(),
  public.list_users(),
  public.save_user(uuid, text, boolean, boolean, boolean, jsonb)
  to authenticated;

notify pgrst, 'reload schema';

select u.email, m.is_admin, m.is_active
from public.members m
join auth.users u on u.id = m.user_id
order by u.created_at;
