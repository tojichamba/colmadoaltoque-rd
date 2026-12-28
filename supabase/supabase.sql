-- Probar primero en una copia: clientes/movimientos asumen columnas que hay que confirmar en CobraFácil.
create table negocios(id uuid primary key default gen_random_uuid(), owner_id uuid not null default auth.uid(),
  nombre text not null, telefono text not null, lat float8 not null, lng float8 not null,
  extendida boolean not null default false, verificado boolean not null default false, bloqueado_hasta timestamptz);
create table if not exists clientes(id uuid primary key default gen_random_uuid(), negocio_id uuid references negocios,
  nombre text not null, telefono text);
create table if not exists movimientos(id uuid primary key default gen_random_uuid(), cliente_id uuid references clientes,
  tipo text check(tipo in('fiado','abono')), monto numeric(12,2) check(monto>0), nota text, fecha timestamptz default now());
create table clientes_fiado(negocio_id uuid references negocios, cliente_id uuid references clientes,
  vecino_id uuid not null, limite numeric(12,2) not null, activo boolean default true, primary key(negocio_id,vecino_id));
create table pedidos(id uuid primary key default gen_random_uuid(), vecino_id uuid not null default auth.uid(),
  negocio_id uuid references negocios, nombre text not null, telefono text not null, sector text not null,
  direccion text not null, referencia text not null, lat float8 not null, lng float8 not null,
  pago text not null check(pago in('efectivo','transferencia','fiado')),
  estado text not null default 'publicado' check(estado in('publicado','por_aprobar','tomado','camino','entregado','cancelado','expirado')),
  acepta_extendido boolean not null default false, subtotal numeric(12,2), envio numeric(12,2), cambio text,
  publicado_at timestamptz not null default now(), tomado_at timestamptz, rechazados uuid[] not null default '{}', audio_path text, detalle text);
create table items_pedido(id bigint generated always as identity primary key, pedido_id uuid not null references pedidos on delete cascade,
  descripcion text not null, cantidad int not null default 1 check(cantidad>0));
create table entregas(pedido_id uuid primary key references pedidos, repartidor text, cobrado numeric(12,2),
  movimiento_id uuid references movimientos, entregado_at timestamptz);

create function km(a float8,b float8,c float8,d float8) returns float8 language sql immutable as
$$select 12742*asin(sqrt(power(sin(radians(c-a)/2),2)+cos(radians(a))*cos(radians(c))*power(sin(radians(d-b)/2),2)))$$;
create function mio(n uuid) returns boolean language sql stable security definer set search_path=public as
$$select exists(select 1 from negocios where id=n and owner_id=auth.uid())$$;

alter table negocios enable row level security;
alter table clientes enable row level security;
alter table movimientos enable row level security;
alter table clientes_fiado enable row level security;
alter table pedidos enable row level security;
alter table items_pedido enable row level security;
alter table entregas enable row level security;
create policy n_ver on negocios for select using(owner_id=auth.uid());
create policy n_crear on negocios for insert with check(owner_id=auth.uid());
create policy n_editar on negocios for update using(owner_id=auth.uid());
revoke insert,update on negocios from anon,authenticated;
grant insert(nombre,telefono,lat,lng), update(nombre,telefono,lat,lng,extendida) on negocios to authenticated;
create policy c_dueno on clientes for all using(mio(negocio_id)) with check(mio(negocio_id));
create policy m_dueno on movimientos for all using(exists(select 1 from clientes c where c.id=cliente_id and mio(c.negocio_id)));
create policy f_dueno on clientes_fiado for all using(mio(negocio_id)) with check(mio(negocio_id));
create policy p_ver on pedidos for select using(vecino_id=auth.uid() or mio(negocio_id));
create policy p_crear on pedidos for insert with check(vecino_id=auth.uid() and estado='publicado' and negocio_id is null and subtotal is null);
create policy i_ver on items_pedido for select using(exists(select 1 from pedidos p where p.id=pedido_id));
create policy i_crear on items_pedido for insert with check(exists(select 1 from pedidos p where p.id=pedido_id and p.vecino_id=auth.uid() and p.estado='publicado'));
create policy e_ver on entregas for select using(exists(select 1 from pedidos p where p.id=pedido_id));

-- Radar sin datos personales. 0-150 s: hasta 3 km; 150-330 s: hasta 6 km.
create function radar(n uuid) returns table(id uuid,sector text,pago text,items text,distancia float8,vence timestamptz,audio_path text)
language sql stable security definer set search_path=public as $$
select p.id,p.sector,p.pago,(select string_agg(i.cantidad||' '||i.descripcion,', ') from items_pedido i where i.pedido_id=p.id),
 km(g.lat,g.lng,p.lat,p.lng),
 p.publicado_at+case when p.acepta_extendido then interval '330 seconds' else interval '150 seconds' end, p.audio_path
from pedidos p join negocios g on g.id=n and g.owner_id=auth.uid() and g.verificado
where p.estado='publicado' and not (g.id=any(p.rechazados))
 and now()<p.publicado_at+case when p.acepta_extendido then interval '330 seconds' else interval '150 seconds' end
 and (km(g.lat,g.lng,p.lat,p.lng)<=3 or (g.extendida and p.acepta_extendido and now()>=p.publicado_at+interval '150 seconds' and km(g.lat,g.lng,p.lat,p.lng)<=6))
 and (p.pago<>'fiado' or exists(select 1 from clientes_fiado f where f.negocio_id=n and f.vecino_id=p.vecino_id and f.activo))
$$;

-- Toma atómica: solo un colmado gana.
create function tomar_pedido(p uuid,n uuid,sub numeric,nuevo_cambio text default null,lo_que_envio text default null) returns void
language plpgsql security definer set search_path=public as $$
declare d float8;
begin
 perform 1 from negocios where id=n and owner_id=auth.uid() and verificado and coalesce(bloqueado_hasta,now())<=now() for update;
 if not found then raise exception 'Colmado no habilitado'; end if;
 if (select count(*) from pedidos where negocio_id=n and estado in('por_aprobar','tomado','camino'))>=3 then raise exception 'Límite de pedidos activos'; end if;
 perform 1 from pedidos where id=p for update;
 select distancia into d from radar(n) r where r.id=p;
 if d is null or sub is null or sub<=0 then raise exception 'Pedido no disponible o total inválido'; end if;
 if not exists(select 1 from items_pedido where pedido_id=p) and coalesce(lo_que_envio,'')='' then raise exception 'Escribe lo que vas a enviar'; end if;
 update pedidos set detalle=lo_que_envio, negocio_id=n, subtotal=sub, envio=case when d<=3 then 50 else 50+ceil(d-3)*25 end,
  cambio=nullif(nuevo_cambio,''), estado='por_aprobar', tomado_at=now() where id=p;
end $$;

-- Cierre: cobra o anota el fiado una sola vez.
create function cerrar_pedido(p uuid,moto text) returns void language plpgsql security definer set search_path=public as $$
declare o pedidos; f clientes_fiado; debe numeric; t numeric; mov uuid;
begin
 select * into o from pedidos where id=p for update;
 if o.id is null or not mio(o.negocio_id) or o.estado not in('tomado','camino') /* por_aprobar no se puede despachar */ then raise exception 'No se puede cerrar'; end if;
 t:=o.subtotal+o.envio;
 if o.pago='fiado' then
  select * into f from clientes_fiado where negocio_id=o.negocio_id and vecino_id=o.vecino_id and activo for update;
  select coalesce(sum(case when tipo='fiado' then monto else -monto end),0) into debe from movimientos where cliente_id=f.cliente_id;
  if f.cliente_id is null or debe+t>f.limite then raise exception 'Fiado no aprobado o pasa del límite'; end if;
  insert into movimientos(cliente_id,tipo,monto,nota) values(f.cliente_id,'fiado',t,'Pedido '||o.id) returning id into mov;
 end if;
 update pedidos set estado='entregado' where id=p;
 insert into entregas values(p,moto,case when o.pago='fiado' then 0 else t end,mov,now());
end $$;
revoke execute on function radar(uuid),tomar_pedido(uuid,uuid,numeric,text,text),cerrar_pedido(uuid,text) from public,anon;
grant execute on function radar(uuid),tomar_pedido(uuid,uuid,numeric,text,text),cerrar_pedido(uuid,text) to authenticated;

-- El vecino aprueba el total (y el cambio). Si no aprueba, el pedido vuelve al radar.
create function aprobar_pedido(p uuid,ok boolean) returns void language plpgsql security definer set search_path=public as $$
declare o pedidos;
begin
 select * into o from pedidos where id=p and vecino_id=auth.uid() for update;
 if o.id is null or o.estado<>'por_aprobar' then raise exception 'No hay nada que aprobar'; end if;
 if ok then
  if now()>o.tomado_at+interval '5 minutes' then raise exception 'Se venció el tiempo para aprobar'; end if;
  update pedidos set estado='tomado' where id=p;
 else
  update pedidos set estado='publicado', rechazados=rechazados||negocio_id, negocio_id=null, subtotal=null, envio=null, cambio=null, detalle=null, publicado_at=now() where id=p;
 end if;
end $$;
revoke execute on function aprobar_pedido(uuid,boolean) from public,anon;
grant execute on function aprobar_pedido(uuid,boolean) to authenticated;

-- Libera los pedidos sin respuesta en 5 minutos (activar la extensión pg_cron).
create extension if not exists pg_cron;
select cron.schedule('liberar-aprobaciones','* * * * *',$$
 update public.pedidos set estado='publicado', rechazados=rechazados||negocio_id, negocio_id=null, subtotal=null, envio=null, cambio=null, detalle=null, publicado_at=now()
 where estado='por_aprobar' and now()>tomado_at+interval '5 minutes'$$);

-- Notas de voz: bucket privado; cada vecino sube en su carpeta <uid>/archivo.
insert into storage.buckets(id,name,public,file_size_limit) values('notas-voz','notas-voz',false,524288);
create function puede_oir(ruta text) returns boolean language sql stable security definer set search_path=public as $$
select exists(select 1 from pedidos p where p.audio_path=ruta and split_part(ruta,'/',1)=p.vecino_id::text and (
 mio(p.negocio_id) or exists(select 1 from negocios n cross join lateral radar(n.id) r where n.owner_id=auth.uid() and r.id=p.id)))
$$;
create policy voz_subir on storage.objects for insert to authenticated
 with check(bucket_id='notas-voz' and (storage.foldername(name))[1]=auth.uid()::text);
create policy voz_oir on storage.objects for select to authenticated
 using(bucket_id='notas-voz' and ((storage.foldername(name))[1]=auth.uid()::text or public.puede_oir(name)));
