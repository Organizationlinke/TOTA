begin;

truncate table
  public.purchases,
  public.production_items,
  public.productions,
  public.sales,
  public.adjustments
restart identity;

commit;

select 'المشتريات' as "الجدول", count(*) as "العدد" from public.purchases
union all select 'الإنتاج', count(*) from public.productions
union all select 'خامات الإنتاج', count(*) from public.production_items
union all select 'المبيعات', count(*) from public.sales
union all select 'الجرد والتالف', count(*) from public.adjustments
union all select 'الخامات', count(*) from public.materials
union all select 'المنتجات', count(*) from public.products
union all select 'مكونات الوصفات', count(*) from public.recipe_items;
