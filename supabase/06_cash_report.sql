create or replace function public.report_cash()
returns jsonb
language sql
stable
security definer
set search_path = ''
as $$
  with material_balance as (
    select m.id,
           coalesce((select sum(p.qty) from public.purchases p where p.material_id = m.id), 0)
             - coalesce((select sum(i.qty) from public.production_items i where i.material_id = m.id), 0)
             + coalesce((select sum(a.qty_change) from public.adjustments a where a.material_id = m.id), 0) as qty,
           coalesce((select sum(p.total) from public.purchases p where p.material_id = m.id), 0)
             - coalesce((select sum(i.cost) from public.production_items i where i.material_id = m.id), 0)
             - coalesce((select sum(a.cost) from public.adjustments a where a.material_id = m.id), 0) as value
    from public.materials m
  ),
  product_balance as (
    select p.id,
           coalesce((select sum(h.qty) from public.productions h where h.product_id = p.id), 0)
             - coalesce((select sum(s.qty) from public.sales s where s.product_id = p.id), 0)
             + coalesce((select sum(a.qty_change) from public.adjustments a where a.product_id = p.id), 0) as qty,
           coalesce((select sum(i.cost) from public.production_items i
                     join public.productions h on h.id = i.production_id where h.product_id = p.id), 0)
             - coalesce((select sum(s.cost) from public.sales s where s.product_id = p.id), 0)
             - coalesce((select sum(a.cost) from public.adjustments a where a.product_id = p.id), 0) as value
    from public.products p
  ),
  balance as (
    select 'material' as kind, qty, value from material_balance where abs(qty) >= 0.0005
    union all
    select 'product', qty, value from product_balance where abs(qty) >= 0.0005
  ),
  movement as (
    select date_trunc('month', purchase_date)::date as month, total as spent, 0::numeric as collected
    from public.purchases
    union all
    select date_trunc('month', sale_date)::date, 0, total
    from public.sales
  )
  select jsonb_build_object(
    'materials', (select coalesce(sum(value), 0) from balance where kind = 'material' and qty > 0),
    'products', (select coalesce(sum(value), 0) from balance where kind = 'product' and qty > 0),
    'negative', (select coalesce(sum(value), 0) from balance where qty < 0),
    'negative_count', (select count(*) from balance where qty < 0),
    'months', coalesce((
      select jsonb_agg(jsonb_build_object('month', t.month, 'spent', t.spent, 'collected', t.collected) order by t.month)
      from (select month, sum(spent) as spent, sum(collected) as collected from movement group by month) t
    ), '[]'::jsonb)
  )
  where (select public.allowed('reports') and public.sees_costs());
$$;

revoke execute on function public.report_cash() from public, anon;
grant execute on function public.report_cash() to authenticated;

notify pgrst, 'reload schema';
