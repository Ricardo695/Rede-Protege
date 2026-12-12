-- Rede Protege · Ponto de entrada dos conselheiros
-- Rode este arquivo UMA vez no Supabase: SQL Editor > New query > cole tudo > Run.
-- A hora da entrada é sempre a do servidor (não a do celular).
-- Cada conselheiro marca uma entrada por dia. Só o administrador corrige, sempre com motivo,
-- e a hora original fica guardada.

create table if not exists public.ponto(
  id bigserial primary key,
  conselho_id text,
  user_id uuid not null default auth.uid() references auth.users(id) on delete cascade,
  nome text,
  dia date not null default ((now() at time zone 'America/Belem')::date),
  entrada timestamptz not null default now(),
  aparelho text,
  hora_original timestamptz,
  corrigido_por uuid,
  corrigido_em timestamptz,
  motivo text
);
create unique index if not exists ponto_um_por_dia on public.ponto(user_id, dia);
create index if not exists ponto_conselho_dia on public.ponto(conselho_id, dia);

create or replace function public.ponto_carimbar() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if tg_op = 'INSERT' then
    new.user_id      := auth.uid();
    new.entrada      := now();
    new.dia          := (now() at time zone 'America/Belem')::date;
    new.conselho_id  := (select conselho_id from membros where user_id = auth.uid());
    new.nome         := coalesce((select nome from membros where user_id = auth.uid()), new.nome);
    new.hora_original := null; new.corrigido_por := null; new.corrigido_em := null; new.motivo := null;
  else
    if not sou_admin() then raise exception 'Só o administrador pode corrigir o ponto'; end if;
    if coalesce(trim(new.motivo), '') = '' then raise exception 'Informe o motivo da correção'; end if;
    new.user_id := old.user_id; new.conselho_id := old.conselho_id; new.dia := old.dia; new.nome := old.nome;
    new.hora_original := coalesce(old.hora_original, old.entrada);
    new.corrigido_por := auth.uid(); new.corrigido_em := now();
  end if;
  return new;
end $$;

drop trigger if exists t_ponto on public.ponto;
create trigger t_ponto before insert or update on public.ponto
  for each row execute function public.ponto_carimbar();

alter table public.ponto enable row level security;
grant select, insert, update, delete on public.ponto to authenticated;
grant usage, select on sequence public.ponto_id_seq to authenticated;

drop policy if exists ponto_ler on public.ponto;
drop policy if exists ponto_marcar on public.ponto;
drop policy if exists ponto_corrigir on public.ponto;
drop policy if exists ponto_apagar on public.ponto;
create policy ponto_ler on public.ponto for select to authenticated
  using (conselho_id = meu_conselho() or sou_admin());
create policy ponto_marcar on public.ponto for insert to authenticated
  with check (user_id = auth.uid() and exists (select 1 from membros m where m.user_id = auth.uid() and m.papel = 'conselheiro' and m.ativo));
create policy ponto_corrigir on public.ponto for update to authenticated
  using (sou_admin()) with check (sou_admin());
create policy ponto_apagar on public.ponto for delete to authenticated
  using (sou_admin());
