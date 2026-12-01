-- ============================================================================
-- Separar en productos propios (lista AGT 2026):
--  * FRANELA CAMU      <- colores "CAMU ..." de FRANELA UNISEX. 7.8 / 10 / 5.
--    El color queda sin "CAMU " (ya es camuflada), para no cobrar el +1 doble.
--  * OVERSIZE ACID WASH <- color "ACID WASH" de OVERSIZE. 12.5 / 15.5 / 9.
-- Se mueve el inventario de cada tienda y los traslados pendientes.
-- Los joggers camuflados no se tocan.
-- ============================================================================
begin;

create temp table _sep (origen text, nuevo text, patron text, quita text, mayor numeric, detal numeric, costo numeric) on commit drop;
insert into _sep values
  ('FRANELAUNISEX', 'FRANELA CAMU',       '^CAMU',      '^CAMU\s*', 7.8, 10, 5),
  ('OVERSIZE',      'OVERSIZE ACID WASH', '^ACID WASH$', '^ACID WASH$', 12.5, 15.5, 9);

create temp table _par on commit drop as
  select o.id as origen_id, s.nuevo, s.patron, s.quita, s.mayor, s.detal, s.costo, o.category, o.subcategory, o.sizes, o.emoji,
         (select coalesce(jsonb_agg(regexp_replace(c, s.quita, '')) filter (where regexp_replace(c, s.quita, '') <> ''), '[]'::jsonb)
            from jsonb_array_elements_text(o.colors) c where upper(c) ~ s.patron) as colores
    from public.products o join _sep s
      on o.web = false and regexp_replace(public.norm_name(o.name), 'FACTURACION$', '') = s.origen;

insert into public.products (name, category, subcategory, retail_price, wholesale_price, sizes, colors, web, emoji)
select p.nuevo, p.category, p.subcategory, p.detal, p.mayor, p.sizes, p.colores, false, p.emoji
  from _par p
 where not exists (select 1 from public.products x where x.web = false and public.norm_name(x.name) = public.norm_name(p.nuevo));

create temp table _map on commit drop as
  select p.*, x.id as nuevo_id from _par p
    join public.products x on x.web = false and public.norm_name(x.name) = public.norm_name(p.nuevo);

insert into public.product_costs (product_id, cost) select nuevo_id, costo from _map
  on conflict (product_id) do update set cost = excluded.cost, updated_at = now();

-- Inventario de cada tienda.
insert into public.product_stock (product_id, location_id, size, color, qty, min_stock)
  select m.nuevo_id, s.location_id, s.size, regexp_replace(upper(s.color), m.quita, ''), sum(s.qty), max(s.min_stock)
    from public.product_stock s join _map m on s.product_id = m.origen_id and upper(s.color) ~ m.patron
   group by m.nuevo_id, s.location_id, s.size, regexp_replace(upper(s.color), m.quita, '')
  on conflict (product_id, location_id, size, color) do update set qty = public.product_stock.qty + excluded.qty;
delete from public.product_stock s using _map m where s.product_id = m.origen_id and upper(s.color) ~ m.patron;

-- Traslados pendientes.
update public.transfer_requests r set product_id = m.nuevo_id, color = regexp_replace(upper(r.color), m.quita, '')
  from _map m where r.product_id = m.origen_id and upper(r.color) ~ m.patron;

-- El producto original ya no ofrece esos colores.
update public.products o set colors = (select coalesce(jsonb_agg(c), '[]'::jsonb) from jsonb_array_elements_text(o.colors) c where upper(c) !~ m.patron)
  from _map m where o.id = m.origen_id;

select x.name, x.wholesale_price as mayor, x.retail_price as detal, c.cost as costo, x.stock as piezas, x.colors as colores
  from public.products x left join public.product_costs c on c.product_id = x.id
 where x.web = false and (public.norm_name(x.name) in ('FRANELACAMU', 'OVERSIZEACIDWASH', 'FRANELAUNISEX')
                          or regexp_replace(public.norm_name(x.name), 'FACTURACION$', '') = 'OVERSIZE')
 order by x.name;
commit;
