-- Rede Protege · v1.2 · senha provisória dada pelo administrador (sem recuperação por e-mail)
alter table public.membros add column if not exists trocar_senha boolean not null default false;

-- O administrador define uma senha provisória para um conselheiro (não dá acesso aos casos)
create or replace function public.admin_senha_provisoria(p_user uuid, p_senha text)
returns boolean language plpgsql security definer set search_path = public, extensions as $$
begin
  if not sou_admin() then raise exception 'Só o administrador'; end if;
  if not exists(select 1 from membros where user_id = p_user and papel = 'conselheiro') then raise exception 'Conselheiro não encontrado'; end if;
  if length(coalesce(p_senha,'')) < 4 then raise exception 'Senha curta'; end if;
  update auth.users set encrypted_password = crypt('rp#' || p_senha || '#protege', gen_salt('bf')), updated_at = now() where id = p_user;
  update membros set trocar_senha = true where user_id = p_user;
  return true;
end $$;

-- O conselheiro avisa que já trocou a senha provisória
create or replace function public.senha_trocada()
returns boolean language sql security definer set search_path = public as $$
  update membros set trocar_senha = false where user_id = auth.uid() returning true
$$;

-- O administrador bloqueia ou desbloqueia um conselheiro no servidor
create or replace function public.admin_bloquear(p_user uuid, p_ativo boolean)
returns boolean language plpgsql security definer set search_path = public as $$
begin
  if not sou_admin() then raise exception 'Só o administrador'; end if;
  update membros set ativo = p_ativo where user_id = p_user and papel = 'conselheiro';
  return found;
end $$;

revoke execute on function public.admin_senha_provisoria(uuid,text), public.senha_trocada(), public.admin_bloquear(uuid,boolean) from anon, public;
grant execute on function public.admin_senha_provisoria(uuid,text), public.senha_trocada(), public.admin_bloquear(uuid,boolean) to authenticated;
