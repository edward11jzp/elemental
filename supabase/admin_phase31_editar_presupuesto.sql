-- ============================================================================
-- Fase 31 - Editar y descartar presupuestos pendientes.
--
-- update_quote: reemplaza un presupuesto (cotizacion no facturada) por su
-- version nueva, conservando el mismo numero COT-... Usa create_sale para
-- validar precios y armar los totales igual que siempre.
-- discard_quote: lo marca como descartado (cancelado); no toca inventario.
-- Idempotente.
-- ============================================================================

create or replace function public.update_quote(p_id text, p jsonb) returns jsonb
language plpgsql security definer set search_path = public as $$
declare q public.sales; nueva jsonb;
begin
  if not public.can('Ventas') then raise exception 'forbidden'; end if;
  select * into q from public.sales where id = p_id for update;
  if not found or q.doc <> 'cotizacion' then raise exception 'Ese presupuesto no existe'; end if;
  if q.converted_to is not null then raise exception 'Ese presupuesto ya se facturo en %', q.converted_to; end if;
  if q.pay = 'cancelado' then raise exception 'Ese presupuesto fue descartado'; end if;
  if not (public.is_manager() or q.location_id is not distinct from public.my_location()) then
    raise exception 'Solo la tienda del presupuesto puede editarlo';
  end if;
  nueva := public.create_sale((p - 'fromQuote' - 'encargo' - 'shipping') || jsonb_build_object('doc', 'cotizacion'));
  delete from public.sales where id = p_id;
  update public.sales set id = p_id where id = nueva->>'id';
  return (select to_jsonb(s) from public.sales s where s.id = p_id);
end $$;
grant execute on function public.update_quote(text, jsonb) to authenticated;

create or replace function public.discard_quote(p_id text) returns void
language plpgsql security definer set search_path = public as $$
declare q public.sales;
begin
  if not public.can('Ventas') then raise exception 'forbidden'; end if;
  select * into q from public.sales where id = p_id for update;
  if not found or q.doc <> 'cotizacion' then raise exception 'Ese presupuesto no existe'; end if;
  if q.converted_to is not null then raise exception 'Ese presupuesto ya se facturo'; end if;
  if not (public.is_manager() or q.location_id is not distinct from public.my_location()) then
    raise exception 'Solo la tienda del presupuesto puede descartarlo';
  end if;
  update public.sales set pay = 'cancelado' where id = p_id;
end $$;
grant execute on function public.discard_quote(text) to authenticated;
