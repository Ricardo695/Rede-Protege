-- Rede Protege · v1.1 · fotos da escala (arquivos do Conselho, não de um caso)
-- caminho: <conselho>/conselho/<arquivo>  — qualquer conselheiro do Conselho lê e envia
create policy arquivos_conselho_ler on storage.objects for select to authenticated
  using (bucket_id = 'arquivos' and (storage.foldername(name))[1] = meu_conselho() and (storage.foldername(name))[2] = 'conselho');
create policy arquivos_conselho_enviar on storage.objects for insert to authenticated
  with check (bucket_id = 'arquivos' and (storage.foldername(name))[1] = meu_conselho() and (storage.foldername(name))[2] = 'conselho');
