-- ============================================================================
-- 1) LEGGINS = "LICRA" de la lista AGT 2026: mayor 13, detal 16.5, costo 8.
-- 2) Separar "GORRAS" (el tipo estaba como color) en un producto por tipo,
--    con su precio. El inventario de cada tienda pasa a su gorra; lo mismo
--    los traslados pendientes. Al final se borra "GORRAS" si quedo vacia.
-- ============================================================================
begin;

update public.products set retail_price = 16.5, wholesale_price = 13
 where web = false and regexp_replace(public.norm_name(name), 'FACTURACION$', '') = 'LEGGINS';
insert into public.product_costs (product_id, cost)
  select id, 8 from public.products
   where web = false and regexp_replace(public.norm_name(name), 'FACTURACION$', '') = 'LEGGINS'
  on conflict (product_id) do update set cost = excluded.cost, updated_at = now();

create temp table _old on commit drop as
  select * from public.products where web = false and regexp_replace(public.norm_name(name), 'FACTURACION$', '') = 'GORRAS';

-- tipo (color viejo) -> gorra nueva. Malla y visera quedan juntas con su color.
create temp table _tipos (nombre text, colores text[], mayor numeric, detal numeric, costo numeric, guarda_color boolean) on commit drop;
insert into _tipos values
  ('GORRA ACRILICA',     array['ACRILICA'],          6,   8.5, 3, false),
  ('GORRA PLANA',        array['PLANA'],             6.5, 10,  3, false),
  ('GORRA DRILL',        array['DRILL'],             6,   8.5, 3, false),
  ('GORRA MALLA/VISERA', array['MALLA', 'VISERA'],   5,   6.5, 3, true);

create temp table _nuevas (id uuid, nombre text, colores text[], guarda_color boolean) on commit drop;
with ins as (
  insert into public.products (name, category, subcategory, retail_price, wholesale_price, sizes, web, emoji, colors)
  select t.nombre, o.category, o.subcategory, t.detal, t.mayor, '[]'::jsonb, false, o.emoji,
         case when t.guarda_color then to_jsonb(t.colores) else '[]'::jsonb end
    from _tipos t cross join _old o
   where not exists (select 1 from public.products p where p.web = false and public.norm_name(p.name) = public.norm_name(t.nombre))
  returning id, name
)
insert into _nuevas select ins.id, t.nombre, t.colores, t.guarda_color from ins join _tipos t on t.nombre = ins.name;
insert into _nuevas
  select p.id, t.nombre, t.colores, t.guarda_color from public.products p join _tipos t on public.norm_name(p.name) = public.norm_name(t.nombre)
   where p.web = false and p.id not in (select id from _nuevas);

insert into public.product_costs (product_id, cost)
  select n.id, t.costo from _nuevas n join _tipos t on t.nombre = n.nombre
  on conflict (product_id) do update set cost = excluded.cost, updated_at = now();

-- Inventario de cada tienda -> su gorra.
insert into public.product_stock (product_id, location_id, size, color, qty, min_stock)
  select n.id, s.location_id, s.size, case when n.guarda_color then upper(s.color) else '' end, sum(s.qty), max(s.min_stock)
    from public.product_stock s join _old o on o.id = s.product_id
    join _nuevas n on upper(s.color) = any (n.colores)
   group by n.id, s.location_id, s.size, case when n.guarda_color then upper(s.color) else '' end
  on conflict (product_id, location_id, size, color) do update set qty = public.product_stock.qty + excluded.qty;
delete from public.product_stock s using _old o, _nuevas n
 where s.product_id = o.id and upper(s.color) = any (n.colores);

-- Traslados pendientes -> su gorra.
update public.transfer_requests r set product_id = n.id, color = case when n.guarda_color then upper(r.color) else '' end
  from _old o, _nuevas n where r.product_id = o.id and upper(r.color) = any (n.colores);

-- Borrar GORRAS solo si ya no le queda inventario (lo que no tenia tipo se queda y se avisa).
delete from public.products p using _old o
 where p.id = o.id and not exists (select 1 from public.product_stock s where s.product_id = o.id and s.qty <> 0);

select p.name, p.wholesale_price as mayor, p.retail_price as detal, c.cost as costo, p.stock as piezas
  from public.products p left join public.product_costs c on c.product_id = p.id
 where p.web = false and (public.norm_name(p.name) like 'GORRA%' or public.norm_name(p.name) = 'LEGGINS')
 order by p.name;
commit;
