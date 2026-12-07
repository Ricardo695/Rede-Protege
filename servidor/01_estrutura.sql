-- =====================================================================
-- Rede Protege · RCMsistemas · Estrutura do servidor (Supabase) v1
-- Regras principais:
--  * cada conselheiro só vê os próprios casos e os compartilhados com ele;
--  * o administrador NÃO vê o conteúdo dos casos (sigilo do ECA / LGPD);
--  * nada é acessível sem login (o papel "anon" não recebe permissão).
-- =====================================================================

-- ---------- Tabelas ----------
create table if not exists public.conselhos(
  id text primary key,
  nome text not null,
  cidade text,
  uf text,
  dados jsonb not null default '{}'::jsonb,      -- timbrado, números de emergência, etc.
  atualizado_em timestamptz not null default now(),
  atualizado_por uuid
);

create table if not exists public.membros(
  user_id uuid primary key references auth.users(id) on delete cascade,
  conselho_id text references public.conselhos(id),
  local_id text,                                  -- id do usuário dentro do app
  nome text not null,
  cpf text not null unique,
  papel text not null default 'conselheiro' check (papel in ('conselheiro','admin')),
  ativo boolean not null default true,
  validade date,
  nome_escala text,
  criado_em timestamptz not null default now()
);

create table if not exists public.licencas(
  codigo text primary key,
  conselho_id text not null references public.conselhos(id),
  nome text,
  validade date,
  status text not null default 'ativa' check (status in ('ativa','bloqueada')),
  usada_por uuid references auth.users(id),
  usada_em timestamptz,
  criado_em timestamptz not null default now()
);

create table if not exists public.casos(
  id text primary key,
  conselho_id text not null references public.conselhos(id),
  dono uuid not null references auth.users(id),
  participantes uuid[] not null default '{}',
  numero text,
  dados jsonb not null,
  atualizado_em timestamptz not null default now(),
  atualizado_por uuid
);
create index if not exists casos_conselho_idx on public.casos(conselho_id);
create index if not exists casos_dono_idx on public.casos(dono);

create table if not exists public.convites(
  caso_id text not null references public.casos(id) on delete cascade,
  de uuid not null references auth.users(id),
  para uuid not null references auth.users(id),
  numero text,
  status text not null default 'pendente' check (status in ('pendente','aceito','recusado','removido')),
  criado_em timestamptz not null default now(),
  respondido_em timestamptz,
  primary key(caso_id, para)
);

create table if not exists public.conselho_docs(   -- rede de proteção, escalas, lista de conselheiros...
  conselho_id text not null references public.conselhos(id),
  chave text not null,
  dados jsonb not null,
  atualizado_em timestamptz not null default now(),
  atualizado_por uuid,
  primary key(conselho_id, chave)
);

create table if not exists public.alertas(           -- pedidos de reforço de segurança
  id text primary key,
  conselho_id text not null references public.conselhos(id),
  dados jsonb not null,
  criado_em timestamptz not null default now()
);

create table if not exists public.assinaturas(
  user_id uuid primary key references auth.users(id) on delete cascade,
  imagem text not null,
  atualizado_em timestamptz not null default now()
);

create table if not exists public.acessos(
  id bigserial primary key,
  conselho_id text,
  user_id uuid default auth.uid(),
  nome text,
  acao text not null,
  aparelho text,
  em timestamptz not null default now()
);

-- ---------- Funções de apoio (não expõem dados) ----------
create or replace function public.meu_conselho() returns text
language sql stable security definer set search_path = public as $$
  select conselho_id from membros
  where user_id = auth.uid() and ativo and papel = 'conselheiro'
    and (validade is null or validade >= current_date)
$$;

create or replace function public.sou_admin() returns boolean
language sql stable security definer set search_path = public as $$
  select exists(select 1 from membros where user_id = auth.uid() and papel = 'admin' and ativo)
$$;

create or replace function public.pode_ver_caso(cid text) returns boolean
language sql stable security definer set search_path = public as $$
  select exists(select 1 from casos c
    where c.id = cid and c.conselho_id = meu_conselho()
      and (c.dono = auth.uid() or auth.uid() = any(c.participantes)))
$$;

-- Primeiro acesso do conselheiro com o código da licença
create or replace function public.ativar_licenca(p_codigo text, p_nome text, p_cpf text, p_local_id text)
returns text language plpgsql security definer set search_path = public as $$
declare l licencas;
begin
  if auth.uid() is null then raise exception 'Sem login'; end if;
  select * into l from licencas where codigo = upper(trim(p_codigo)) for update;
  if not found or l.status <> 'ativa' then raise exception 'Código inválido ou bloqueado'; end if;
  if l.validade is not null and l.validade < current_date then raise exception 'Licença vencida'; end if;
  if l.usada_por is not null and l.usada_por <> auth.uid() then raise exception 'Este código já foi usado'; end if;
  insert into membros(user_id, conselho_id, local_id, nome, cpf, papel, validade)
    values (auth.uid(), l.conselho_id, p_local_id, p_nome, regexp_replace(p_cpf,'\D','','g'), 'conselheiro', l.validade)
    on conflict (user_id) do update set conselho_id = excluded.conselho_id, validade = excluded.validade, ativo = true;
  update licencas set usada_por = auth.uid(), usada_em = now() where codigo = l.codigo;
  return l.conselho_id;
end $$;

-- Aceitar / recusar compartilhamento
create or replace function public.responder_convite(p_caso text, p_aceitar boolean)
returns boolean language plpgsql security definer set search_path = public as $$
begin
  update convites set status = case when p_aceitar then 'aceito' else 'recusado' end, respondido_em = now()
    where caso_id = p_caso and para = auth.uid() and status = 'pendente';
  if not found then raise exception 'Convite não encontrado'; end if;
  if p_aceitar then
    update casos set participantes = array(select distinct unnest(participantes || auth.uid())) where id = p_caso;
  end if;
  return true;
end $$;

-- Parar de compartilhar (só o dono do caso)
create or replace function public.remover_participante(p_caso text, p_user uuid)
returns boolean language plpgsql security definer set search_path = public as $$
begin
  update casos set participantes = array_remove(participantes, p_user) where id = p_caso and dono = auth.uid();
  if not found then raise exception 'Só o dono do caso pode remover'; end if;
  update convites set status = 'removido', respondido_em = now() where caso_id = p_caso and para = p_user;
  return true;
end $$;

-- Fim de mandato: o administrador passa os casos ao sucessor sem ver o conteúdo
create or replace function public.transferir_casos(p_de uuid, p_para uuid)
returns integer language plpgsql security definer set search_path = public as $$
declare n integer;
begin
  if not sou_admin() then raise exception 'Só o administrador'; end if;
  update casos set dono = p_para, participantes = array_remove(participantes, p_para) where dono = p_de;
  get diagnostics n = row_count;
  return n;
end $$;

-- Espaço usado (para o painel do administrador)
create or replace function public.espaco_usado()
returns jsonb language sql stable security definer set search_path = public, storage as $$
  select jsonb_build_object(
    'banco_bytes', pg_database_size(current_database()),
    'arquivos_bytes', coalesce((select sum((metadata->>'size')::bigint) from storage.objects where bucket_id = 'arquivos'),0),
    'arquivos', (select count(*) from storage.objects where bucket_id = 'arquivos'))
  where sou_admin()
$$;

-- Carimbo de atualização
create or replace function public.carimbar() returns trigger language plpgsql as $$
begin new.atualizado_em = now(); new.atualizado_por = auth.uid(); return new; end $$;
drop trigger if exists t_casos on public.casos;
create trigger t_casos before insert or update on public.casos for each row execute function public.carimbar();
drop trigger if exists t_docs on public.conselho_docs;
create trigger t_docs before insert or update on public.conselho_docs for each row execute function public.carimbar();
drop trigger if exists t_conselhos on public.conselhos;
create trigger t_conselhos before insert or update on public.conselhos for each row execute function public.carimbar();

-- Impede que um participante troque o dono ou a lista de participantes por fora das funções acima
create or replace function public.proteger_caso() returns trigger language plpgsql as $$
begin
  if current_user = 'authenticated' then
    if new.dono <> old.dono or new.participantes <> old.participantes or new.conselho_id <> old.conselho_id then
      raise exception 'Alteração não permitida';
    end if;
  end if;
  return new;
end $$;
drop trigger if exists t_proteger_caso on public.casos;
create trigger t_proteger_caso before update on public.casos for each row execute function public.proteger_caso();

-- ---------- Segurança por linha (RLS) ----------
alter table public.conselhos     enable row level security;
alter table public.membros       enable row level security;
alter table public.licencas      enable row level security;
alter table public.casos         enable row level security;
alter table public.convites      enable row level security;
alter table public.conselho_docs enable row level security;
alter table public.alertas       enable row level security;
alter table public.assinaturas   enable row level security;
alter table public.acessos       enable row level security;

revoke all on all tables in schema public from anon;
grant select, insert, update, delete on public.conselhos, public.membros, public.licencas, public.casos,
  public.convites, public.conselho_docs, public.alertas, public.assinaturas, public.acessos to authenticated;
grant usage, select on sequence public.acessos_id_seq to authenticated;
revoke execute on all functions in schema public from anon;
grant execute on function public.meu_conselho(), public.sou_admin(), public.pode_ver_caso(text),
  public.ativar_licenca(text,text,text,text),
  public.responder_convite(text,boolean), public.remover_participante(text,uuid),
  public.transferir_casos(uuid,uuid), public.espaco_usado() to authenticated;

-- conselhos
create policy conselhos_ler on public.conselhos for select to authenticated using (id = meu_conselho() or sou_admin());
create policy conselhos_editar on public.conselhos for update to authenticated using (id = meu_conselho() or sou_admin()) with check (id = meu_conselho() or sou_admin());
create policy conselhos_criar on public.conselhos for insert to authenticated with check (sou_admin());

-- membros (nomes dos colegas para compartilhar e ver quem está on-line)
create policy membros_ler on public.membros for select to authenticated using (user_id = auth.uid() or conselho_id = meu_conselho() or sou_admin());
create policy membros_admin on public.membros for update to authenticated using (sou_admin()) with check (sou_admin());

-- licenças: só o administrador
create policy licencas_admin on public.licencas for all to authenticated using (sou_admin()) with check (sou_admin());

-- casos: dono e participantes; o administrador NÃO tem acesso
create policy casos_ler on public.casos for select to authenticated
  using (conselho_id = meu_conselho() and (dono = auth.uid() or auth.uid() = any(participantes)));
create policy casos_criar on public.casos for insert to authenticated
  with check (conselho_id = meu_conselho() and dono = auth.uid());
create policy casos_editar on public.casos for update to authenticated
  using (conselho_id = meu_conselho() and (dono = auth.uid() or auth.uid() = any(participantes)))
  with check (conselho_id = meu_conselho());
create policy casos_apagar on public.casos for delete to authenticated using (dono = auth.uid());

-- convites de compartilhamento
create policy convites_ler on public.convites for select to authenticated using (de = auth.uid() or para = auth.uid());
create policy convites_criar on public.convites for insert to authenticated
  with check (de = auth.uid() and exists(select 1 from casos c where c.id = caso_id and c.dono = auth.uid())
              and exists(select 1 from membros m where m.user_id = para and m.conselho_id = meu_conselho()));
create policy convites_reenviar on public.convites for update to authenticated using (de = auth.uid()) with check (de = auth.uid());

-- dados comuns do Conselho
create policy docs_ler on public.conselho_docs for select to authenticated using (conselho_id = meu_conselho());
create policy docs_criar on public.conselho_docs for insert to authenticated with check (conselho_id = meu_conselho());
create policy docs_editar on public.conselho_docs for update to authenticated using (conselho_id = meu_conselho()) with check (conselho_id = meu_conselho());

-- alertas de reforço
create policy alertas_ler on public.alertas for select to authenticated using (conselho_id = meu_conselho());
create policy alertas_criar on public.alertas for insert to authenticated with check (conselho_id = meu_conselho());
create policy alertas_editar on public.alertas for update to authenticated using (conselho_id = meu_conselho()) with check (conselho_id = meu_conselho());

-- assinatura: só a própria
create policy assinatura_propria on public.assinaturas for all to authenticated using (user_id = auth.uid()) with check (user_id = auth.uid());

-- registro de acessos
create policy acessos_criar on public.acessos for insert to authenticated with check (user_id = auth.uid());
create policy acessos_ler on public.acessos for select to authenticated using (sou_admin() or user_id = auth.uid());

-- ---------- Arquivos (áudios, fotos) ----------
insert into storage.buckets(id, name, public, file_size_limit)
  values ('arquivos','arquivos', false, 52428800) on conflict (id) do nothing;
-- caminho: <conselho>/<caso>/<arquivo>
create policy arquivos_ler on storage.objects for select to authenticated
  using (bucket_id = 'arquivos' and (storage.foldername(name))[1] = meu_conselho() and pode_ver_caso((storage.foldername(name))[2]));
create policy arquivos_enviar on storage.objects for insert to authenticated
  with check (bucket_id = 'arquivos' and (storage.foldername(name))[1] = meu_conselho() and pode_ver_caso((storage.foldername(name))[2]));

-- ---------- Tempo real ----------
alter publication supabase_realtime add table public.casos, public.convites, public.conselho_docs, public.alertas, public.conselhos;
