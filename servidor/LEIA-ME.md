# Servidor do Rede Protege (Supabase)

- Projeto: rede-protege (organização RCMsistemas, plano Free, região São Paulo)
- Endereço: https://fmxeywxffvyqpivbfsab.supabase.co
- Chave pública (pode ficar no app): sb_publishable_LptPxFrV2efN4X2KeRPYcg__F8FVDpZ
- A chave secreta e a senha do banco NÃO ficam aqui nem no app.

Scripts já aplicados no banco (em ordem):
1. 01_estrutura.sql – tabelas, regras de segurança (RLS), funções, arquivos, tempo real
2. 02_arquivos_conselho.sql – fotos da escala
3. 03_senha_provisoria.sql – senha provisória e bloqueio pelo administrador (sem recuperação por e-mail)

O app só usa o servidor quando o administrador liga em: Painel do administrador → Servidor (nuvem).

## 04_ponto.sql — Ponto de entrada (dez/2026)
Rode uma vez no SQL Editor do Supabase (New query → colar tudo → Run). Cria a tabela do ponto:
a hora é sempre a do servidor, cada conselheiro marca uma entrada por dia e só o administrador
corrige (com motivo obrigatório; a hora original fica guardada).
