# Rede Protege

App de atendimento do Conselho Tutelar, do relato ao SIPIA.
Desenvolvido por **RCMsistemas**.

## O que faz

- Capa com telefone do Conselho e botões de reforço de segurança (PM, Polícia Civil, Guarda Municipal)
- Login individual por conselheiro, ativação por código do Conselho
- Novo atendimento: criança/adolescente, responsável, denunciado (documentos pendentes), denúncia anônima sem campo de nome
- Pasta do caso: relato, áudios com selo digital (SHA-256), cofre do denunciante anônimo, documentos escaneados
- Indicação dos órgãos da rede a acionar, ofícios e relatório no timbrado, com artigos do ECA
- Acompanhamento com prazo e alerta de atraso
- Passo a passo para lançar no SIPIA
- Relatório semanal/mensal do conselheiro
- Painel do administrador: licenças, códigos de ativação, transferência de casos no fim do mandato

## Versão atual

Protótipo: os dados ficam guardados no próprio aparelho (IndexedDB) e funcionam offline.
Próxima etapa: servidor com sincronização entre aparelhos, cobrança de licença e instalação como app.

## Arquivos

- `index.html`: o app completo (abre em qualquer navegador)

---
© RCMsistemas. Todos os direitos reservados. Uso somente com licença autorizada.
