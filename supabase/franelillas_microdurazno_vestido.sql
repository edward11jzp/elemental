-- ============================================================================
-- Ajustes de catalogo (facturacion):
--  * Franelilla Dama y Caballero: mismos precios que las franelas (6.5 / 9 / 4.2).
--  * Franelilla Tiras (dama): referencia nueva, 6.5 / 9 / 4.2 (sin inventario aun).
--  * Microdurazno: 5.5 / 8 / 3.3.
--  * Vestido: se elimina (ya no se vende). Muestra antes cuantas piezas tenia.
-- ============================================================================
begin;

create temp table _precios (nombre text, mayor numeric, detal numeric, costo numeric) on commit drop;
insert into _precios values
  ('FRANELILLA CABALLERO', 6.5, 9, 4.2), ('FRANELILLA DAMA', 6.5, 9, 4.2), ('MICRODURAZNO', 5.5, 8, 3.3);

update public.products p set wholesale_price = x.mayor, retail_price = x.detal
  from _precios x
 where p.web = false and regexp_replace(public.norm_name(p.name), 'FACTURACION$', '') = public.norm_name(x.nombre);
insert into public.product_costs (product_id, cost)
  select p.id, x.costo from public.products p join _precios x
    on regexp_replace(public.norm_name(p.name), 'FACTURACION$', '') = public.norm_name(x.nombre)
   where p.web = false
  on conflict (product_id) do update set cost = excluded.cost, updated_at = now();

-- Franelilla tiras: copia tallas, colores, categoria y emoji de la franelilla de dama.
insert into public.products (name, category, subcategory, retail_price, wholesale_price, sizes, colors, web, emoji)
select 'FRANELILLA TIRAS', 'women', d.subcategory, 9, 6.5, d.sizes, d.colors, false, d.emoji
  from public.products d
 where d.web = false and regexp_replace(public.norm_name(d.name), 'FACTURACION$', '') = 'FRANELILLADAMA'
   and not exists (select 1 from public.products p where p.web = false and public.norm_name(p.name) = 'FRANELILLATIRAS')
 limit 1;
insert into public.product_costs (product_id, cost)
  select id, 4.2 from public.products where web = false and public.norm_name(name) = 'FRANELILLATIRAS'
  on conflict (product_id) do update set cost = excluded.cost, updated_at = now();

-- Vestido: lo que tenia, y se elimina.
select 'VESTIDO eliminado' as accion, p.name, p.stock as piezas_que_tenia
  from public.products p
 where p.web = false and regexp_replace(public.norm_name(p.name), 'FACTURACION$', '') = 'VESTIDO';
delete from public.products p
 where p.web = false and regexp_replace(public.norm_name(p.name), 'FACTURACION$', '') = 'VESTIDO';

select p.name, p.wholesale_price as mayor, p.retail_price as detal, c.cost as costo, p.stock as piezas
  from public.products p left join public.product_costs c on c.product_id = p.id
 where p.web = false and (public.norm_name(p.name) like 'FRANELILLA%' or public.norm_name(p.name) like 'MICRODURAZNO%'
                          or public.norm_name(p.name) like 'VESTIDO%')
 order by p.name;
commit;
