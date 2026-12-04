-- Apartados (decisiones de los socios, 4 dic 2026): el cliente reserva piezas con un pago parcial y paga el resto
-- en abonos. Las piezas salen del inventario desde el apartado (como en una venta), pero:
-- - El Círculo no suma sus gramos mientras haya saldo; al completar el pago suma solo (y genera premios).
-- - En Contabilidad la venta cuenta en la fecha del último abono; los apartados abiertos quedan por fuera
--   (el informe los muestra aparte como dinero recibido por adelantado).
-- - Cada abono lleva su medio de pago y su comisión; la comisión de la venta es la suma de las de sus abonos.
--
-- ventas.apartado_fecha: día en que se apartó (null = venta normal). ventas.apartado_abierto: debe saldo.
-- Mientras está abierto, ventas.fecha es la del apartado; al completar el pago pasa a la del último abono.

alter table public.ventas
  add column apartado_fecha date,
  add column apartado_abierto boolean not null default false,
  add constraint ventas_apartado_solo_cliente check (apartado_fecha is null or aliado_id is null),
  add constraint ventas_apartado_abierto check (not apartado_abierto or apartado_fecha is not null);

create table public.abonos (
  id uuid primary key default gen_random_uuid(),
  venta_id uuid not null references public.ventas (id) on delete cascade,
  fecha date not null default privado.hoy(),
  monto_cop bigint not null check (monto_cop > 0),
  medio_pago_id uuid references public.medios_pago (id) on delete restrict,
  -- Copia del % del medio al registrar el abono (como en las ventas).
  comision_pct numeric(5, 2) not null default 0,
  comision_cop bigint not null default 0,
  nota text check (nota is null or char_length(nota) <= 200),
  created_at timestamptz not null default now()
);

create index abonos_venta_id_idx on public.abonos (venta_id);

-- ---------------------------------------------------------------------------
-- Estado del apartado: se recalcula en la venta (comisión, saldo y fecha)
-- ---------------------------------------------------------------------------

create or replace function privado.ventas_costos()
returns trigger
language plpgsql security definer
set search_path = ''
as $$
declare
  v_pagado bigint;
  v_comision bigint;
  v_ultimo date;
begin
  -- registrar_apartado marca la venta al crearla (antes de las piezas, para que el Círculo no la cuente).
  if tg_op = 'INSERT' and coalesce(current_setting('ss.apartado', true), '') = 'si' then
    new.apartado_fecha := new.fecha;
  end if;

  if new.apartado_fecha is not null then
    select coalesce(sum(a.monto_cop), 0), coalesce(sum(a.comision_cop), 0), max(a.fecha)
    into v_pagado, v_comision, v_ultimo
    from public.abonos a where a.venta_id = new.id;
    new.medio_pago_id := null;
    new.comision_pct := 0;
    new.comision_cop := v_comision;
    new.apartado_abierto := v_pagado < new.monto_cop + new.domicilio_cobrado_cop;
    new.fecha := case when new.apartado_abierto then new.apartado_fecha else greatest(v_ultimo, new.apartado_fecha) end;
    return new;
  end if;

  if tg_op = 'INSERT' or new.medio_pago_id is distinct from old.medio_pago_id then
    new.comision_pct := coalesce((select mp.comision_pct from public.medios_pago mp where mp.id = new.medio_pago_id), 0);
  end if;
  new.comision_cop := round((new.monto_cop + new.domicilio_cobrado_cop) * new.comision_pct / 100)::bigint;
  return new;
end
$$;

drop trigger ventas_costos on public.ventas;
create trigger ventas_costos
before insert or update of medio_pago_id, monto_cop, domicilio_cobrado_cop, apartado_abierto on public.ventas
for each row execute function privado.ventas_costos();

-- Al completar el pago (o volver a deber) se revisan los premios del comprador y de quien lo refirió.
drop trigger ventas_premios on public.ventas;
create trigger ventas_premios
after insert or update of anulada, monto_cop, cliente_id, apartado_abierto on public.ventas
for each row execute function privado.ventas_premios();

-- Cada abono: solo en apartados vigentes, sin pasarse del total, con la comisión de su medio de pago.
create function privado.abonos_validar()
returns trigger
language plpgsql security definer
set search_path = ''
as $$
declare
  v public.ventas;
  v_otros bigint;
begin
  select * into v from public.ventas where id = new.venta_id;
  if v.apartado_fecha is null then
    raise exception 'Solo los apartados reciben abonos';
  end if;
  if v.anulada then
    raise exception 'El apartado está anulado';
  end if;
  select coalesce(sum(a.monto_cop), 0) into v_otros
  from public.abonos a where a.venta_id = new.venta_id and a.id <> new.id;
  if v_otros + new.monto_cop > v.monto_cop + v.domicilio_cobrado_cop then
    raise exception 'El abono supera el saldo (%)', v.monto_cop + v.domicilio_cobrado_cop - v_otros;
  end if;
  if tg_op = 'INSERT' or new.medio_pago_id is distinct from old.medio_pago_id then
    new.comision_pct := coalesce((select mp.comision_pct from public.medios_pago mp where mp.id = new.medio_pago_id), 0);
  end if;
  new.comision_cop := round(new.monto_cop * new.comision_pct / 100)::bigint;
  return new;
end
$$;

create trigger abonos_validar
before insert or update on public.abonos
for each row execute function privado.abonos_validar();

-- Después de cada abono (o de corregirlo o borrarlo), la venta recalcula comisión, saldo y fecha.
create function privado.abonos_venta()
returns trigger
language plpgsql security definer
set search_path = ''
as $$
begin
  update public.ventas set apartado_abierto = apartado_abierto where id = coalesce(new.venta_id, old.venta_id);
  if tg_op = 'UPDATE' and new.venta_id <> old.venta_id then
    update public.ventas set apartado_abierto = apartado_abierto where id = old.venta_id;
  end if;
  return null;
end
$$;

create trigger abonos_venta
after insert or update or delete on public.abonos
for each row execute function privado.abonos_venta();

-- ---------------------------------------------------------------------------
-- Registrar un apartado: la venta (como registrar_venta), su domicilio y el primer abono, todo o nada
-- ---------------------------------------------------------------------------

create function public.registrar_apartado(p jsonb, p_abono jsonb)
returns jsonb
language plpgsql volatile security definer
set search_path = ''
as $$
declare
  r jsonb;
  v_monto bigint := (p_abono ->> 'monto_cop')::bigint;
begin
  if not privado.es_admin() then
    raise exception 'No autorizado';
  end if;
  if v_monto is null or v_monto <= 0 then
    raise exception 'Escribe el abono inicial';
  end if;

  perform set_config('ss.apartado', 'si', true);
  r := public.registrar_venta(p);
  perform set_config('ss.apartado', '', true);

  update public.ventas set
    domicilio_cobrado_cop = coalesce((p_abono ->> 'domicilio_cobrado_cop')::bigint, 0),
    domicilio_pagado_cop = coalesce((p_abono ->> 'domicilio_pagado_cop')::bigint, 0)
  where id = (r ->> 'venta_id')::uuid;

  insert into public.abonos (venta_id, fecha, monto_cop, medio_pago_id)
  values (
    (r ->> 'venta_id')::uuid,
    coalesce((p ->> 'fecha')::date, privado.hoy()),
    v_monto,
    nullif(p_abono ->> 'medio_pago_id', '')::uuid
  );
  return r;
end
$$;

-- ---------------------------------------------------------------------------
-- El Círculo no cuenta los apartados abiertos (mismas funciones, con ese filtro)
-- ---------------------------------------------------------------------------

create or replace function privado.circulo_conteo()
returns table (cliente_id uuid, gramos_propios numeric, gramos_referidos numeric, gramos numeric)
language sql stable
set search_path = ''
as $$
  with reglas as (
    select * from privado.circulo_reglas()
  ),
  por_venta as (
    select v.id, v.cliente_id, v.fecha, v.created_at, coalesce(sum(p.peso_gramos), 0) as gramos
    from public.ventas v
    left join public.cajas ca on ca.venta_id = v.id
    left join public.piezas p on p.caja_id = ca.id
    where not v.anulada and not v.apartado_abierto and v.cliente_id is not null
    group by v.id
  ),
  propios as (
    select cliente_id, sum(gramos) as gramos from por_venta group by cliente_id
  ),
  contables_referido as (
    select pv.cliente_id, pv.gramos,
      row_number() over (partition by pv.cliente_id order by pv.fecha, pv.created_at, pv.id) as n
    from por_venta pv
  ),
  aporte_referidos as (
    select c.referido_por as cliente_id, sum(round(q.gramos * r.porcentaje_referido, 2)) as gramos
    from public.clientes c
    join contables_referido q on q.cliente_id = c.id
    cross join reglas r
    where c.referido_por is not null and (not r.solo_primera_compra_referido or q.n = 1)
    group by c.referido_por
  )
  select c.id,
    coalesce(p.gramos, 0),
    coalesce(a.gramos, 0),
    least(coalesce(p.gramos, 0) + coalesce(a.gramos, 0), r.tope)
  from public.clientes c
  cross join reglas r
  left join propios p on p.cliente_id = c.id
  left join aporte_referidos a on a.cliente_id = c.id
$$;

create or replace function privado.circulo_gramos(p_cliente uuid)
returns numeric
language sql stable
set search_path = ''
as $$
  with reglas as (
    select * from privado.circulo_reglas()
  ),
  por_venta as (
    select v.id, v.cliente_id, v.fecha, v.created_at, coalesce(sum(p.peso_gramos), 0) as gramos
    from public.ventas v
    left join public.cajas ca on ca.venta_id = v.id
    left join public.piezas p on p.caja_id = ca.id
    where not v.anulada and not v.apartado_abierto
      and (v.cliente_id = p_cliente or v.cliente_id in (select id from public.clientes where referido_por = p_cliente))
    group by v.id
  ),
  numeradas as (
    select pv.*, row_number() over (partition by pv.cliente_id order by pv.fecha, pv.created_at, pv.id) as n
    from por_venta pv
  )
  select least(
    coalesce((select sum(gramos) from numeradas where cliente_id = p_cliente), 0)
      + coalesce((
        select sum(round(q.gramos * r.porcentaje_referido, 2))
        from numeradas q cross join reglas r
        where q.cliente_id <> p_cliente and (not r.solo_primera_compra_referido or q.n = 1)
      ), 0),
    (select tope from reglas)
  )
$$;

-- ---------------------------------------------------------------------------
-- Vista contable: la misma, más el estado del apartado y lo abonado
-- ---------------------------------------------------------------------------

create or replace view public.ventas_contables
with (security_invoker = true)
as
select
  v.id,
  v.fecha,
  v.anulada,
  v.cliente_id,
  v.aliado_id,
  case when v.aliado_id is null then 'cliente' else 'aliado' end as tipo,
  v.pagada_aliado_at,
  v.medio_pago_id,
  mp.nombre as medio_pago,
  v.monto_cop,
  v.descuento_cop,
  v.domicilio_cobrado_cop,
  coalesce(p.costo, 0)::bigint as costo_piezas_cop,
  coalesce(p.completo, true) as costo_completo,
  coalesce(p.piezas, 0)::int as piezas,
  v.empaques,
  coalesce(e.unitario, 0)::bigint as empaque_unitario_cop,
  (v.empaques * coalesce(e.unitario, 0))::bigint as empaque_cop,
  v.domicilio_pagado_cop,
  v.comision_pct,
  v.comision_cop,
  (v.monto_cop + v.domicilio_cobrado_cop)::bigint as ingresos_cop,
  (coalesce(p.costo, 0) + v.empaques * coalesce(e.unitario, 0) + v.domicilio_pagado_cop + v.comision_cop)::bigint
    as costos_cop,
  (v.monto_cop + v.domicilio_cobrado_cop
    - coalesce(p.costo, 0) - v.empaques * coalesce(e.unitario, 0) - v.domicilio_pagado_cop - v.comision_cop)::bigint
    as utilidad_cop,
  v.apartado_fecha,
  v.apartado_abierto,
  coalesce(ab.total, 0)::bigint as abonado_cop
from public.ventas v
left join public.medios_pago mp on mp.id = v.medio_pago_id
left join lateral (
  select sum(pz.costo_cop) as costo, bool_and(pz.costo_cop is not null) as completo, count(*) as piezas
  from public.cajas c
  join public.piezas pz on pz.caja_id = c.id
  where c.venta_id = v.id
) p on true
left join lateral (
  select round(g.monto_cop::numeric / g.cantidad) as unitario
  from public.gastos g
  join public.categorias_gasto cg on cg.id = g.categoria_id
  where cg.es_empaque and g.cantidad is not null and g.fecha <= v.fecha
  order by g.fecha desc, g.created_at desc
  limit 1
) e on true
left join lateral (
  select sum(a.monto_cop) as total from public.abonos a where a.venta_id = v.id
) ab on true;

-- ---------------------------------------------------------------------------
-- Permisos: solo los admins
-- ---------------------------------------------------------------------------

alter table public.abonos enable row level security;
create policy admin_todo on public.abonos for all to authenticated
  using (privado.es_admin()) with check (privado.es_admin());

revoke all on public.abonos, public.ventas_contables from anon;
revoke execute on function privado.abonos_validar(), privado.abonos_venta() from public, anon;
revoke execute on function public.registrar_apartado(jsonb, jsonb) from public, anon;
grant execute on function public.registrar_apartado(jsonb, jsonb) to authenticated;
