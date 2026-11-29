-- ============================================================================
-- Precios actualizados AGT 2026 (mayor, detal, costo) para el catalogo de
-- facturacion. Empareja por nombre (sin acentos). Guarda respaldo antes.
-- Deshacer:
--   update public.products p set retail_price = r.retail_price, wholesale_price = r.wholesale_price
--     from public.precios_agt2026_respaldo r where r.id = p.id;
--   update public.product_costs c set cost = r.cost from public.precios_agt2026_respaldo r
--     where r.id = c.product_id and r.cost is not null;
-- ============================================================================

begin;

create table if not exists public.precios_agt2026_respaldo as
  select p.id, p.name, p.retail_price, p.wholesale_price, c.cost
    from public.products p left join public.product_costs c on c.product_id = p.id
   where p.web = false;
alter table public.precios_agt2026_respaldo enable row level security;

create temp table _lista (producto text, mayor numeric, detal numeric, costo numeric) on commit drop;
create temp table _mapa (producto text, sistema text) on commit drop;

insert into _lista values
  ('CHEMISE', 11, 14, 8), ('FRANELA UNISEX', 6.5, 9, 4.2), ('FRANELA DE DAMA', 6.5, 9, 3.8),
  ('FRANELA DE NINO', 6.5, 9, 3.5), ('JOGGER', 11.8, 15, 8), ('PULLOVER', 16.8, 23, 12),
  ('HOODIE', 18.8, 25, 15), ('HOODIE CIERRE', 19.8, 26, 16), ('OVERSIZE', 9.8, 13.5, 6.5),
  ('SHORT', 9.5, 10, 6.5), ('CUELLO V', 7.5, 10, 4.8), ('BODY BEBE', 6, 9, 3.15),
  ('CROP TOP', 6.5, 9, 4.2), ('FRANELA MGA LRG', 11, 13, 5.5), ('MEDIAS', 3.5, 5, 3),
  ('TULA', 5.5, 7, 5.5), ('CHEMISE MNG LRG', 13, 16, 12);

-- Producto de la lista -> producto(s) del sistema.
insert into _mapa values
  ('CHEMISE', 'CHEMISE'), ('CHEMISE', 'CHEMISE DAMA'), ('CHEMISE', 'CHEMISE NINO'),
  ('FRANELA UNISEX', 'FRANELA UNISEX'), ('FRANELA DE DAMA', 'FRANELA DAMA'), ('FRANELA DE NINO', 'FRANELA NINO'),
  ('JOGGER', 'JOGGER CABALLERO'), ('JOGGER', 'JOGGER DAMA'), ('JOGGER', 'JOGGER NINO'),
  ('PULLOVER', 'SUETER'), ('PULLOVER', 'SUETER NINO'),
  ('HOODIE', 'HOODIE'), ('HOODIE', 'HOODIE NINO'),
  ('HOODIE CIERRE', 'CHAQUETA'), ('HOODIE CIERRE', 'CHAQUETA NINO'),
  ('OVERSIZE', 'OVERSIZE'),
  ('SHORT', 'SHORT CABALLERO'), ('SHORT', 'SHORT DAMA'), ('SHORT', 'BERMUDAS'),
  ('CUELLO V', 'FRANELA CUELLO V'), ('CUELLO V', 'FRANELA CUELLO V DAMA'),
  ('BODY BEBE', 'BODY NINO'), ('CROP TOP', 'CROP TOP'),
  ('FRANELA MGA LRG', 'FRANELA MANGA LRG'), ('FRANELA MGA LRG', 'FRANELA MANGA LRG DAMA'),
  ('MEDIAS', 'MEDIAS'), ('TULA', 'TULA'), ('CHEMISE MNG LRG', 'CHEMISE MANGA LRG');

create temp table _match on commit drop as
  select distinct p.id, l.producto, l.mayor, l.detal, l.costo
    from _mapa m join _lista l on l.producto = m.producto
    join public.products p on p.web = false
     and regexp_replace(public.norm_name(p.name), 'FACTURACION$', '') = public.norm_name(m.sistema);

update public.products p set retail_price = m.detal, wholesale_price = m.mayor
  from _match m where p.id = m.id;
insert into public.product_costs (product_id, cost)
  select id, costo from _match
  on conflict (product_id) do update set cost = excluded.cost, updated_at = now();

-- Resultado: que quedo y que falta.
select p.name as producto, p.wholesale_price as mayor, p.retail_price as detal, c.cost as costo,
       coalesce(m.producto, '-- NO ESTA EN LA LISTA, revisar') as segun_lista
  from public.products p
  left join public.product_costs c on c.product_id = p.id
  left join _match m on m.id = p.id
 where p.web = false
 order by (m.id is null) desc, p.name;
commit;
