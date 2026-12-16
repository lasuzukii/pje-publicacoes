# Arquitetura: modelo de dados (SQLite) e API

> Seções 4 e 5. Índice: [API.md](../API.md).

## 4. Modelo de dados (SQLite)

```
perfis(id, nome, oab_numero, oab_uf, email, receber_email, criado_em, ultima_sincronizacao)
publicacoes(id [id do PJe], data_disponibilizacao, tribunal, tipo_comunicacao, orgao,
            numero_processo, numero_processo_mascara, classe, tipo_documento, link,
            texto_html, texto, destinatarios_json, advogados_json, criado_em)
publicacoes_fts(texto, numero_processo, orgao, classe, tribunal)   -- índice de busca
perfil_publicacao(perfil_id, publicacao_id, lida, favorita, nota, encontrada_em, prazo_data_editada,
                  prazo_definido_por/nome/em, prazo_confirmado_data/por/nome/em)  -- prazo: igual no escritório
escritorios(id, nome, tipo ['individual'|'escritorio'], criado_em)       -- perfis.escritorio_id aponta para cá
usuarios(id, sub [Cognito], email, nome, foto_url, escritorio_id, papel ['dono'|'membro'], perfil_id, ...)
convites(id, escritorio_id, email, codigo, criado_por, criado_em, aceito_em)
notificacoes(id, usuario_id, tipo ['mencao'], autor_id, autor_nome, perfil_id, publicacao_id, anotacao_id,
             trecho, criada_em, lida_em)   -- uma por (usuario, anotacao)
resumos(id, perfil_id, data, total, novas, enviado_email_em, criado_em)
processos_acompanhados(perfil_id, numero_processo, criado_em)              -- Salvas > Processos
clientes(id, perfil_id, nome, nome_busca [sem acento], criado_em)          -- Salvas > Clientes (só processos do advogado, v1.12)
situacoes_processo(perfil_id, numero_processo, status, fase, decisao, encerramento,
                   definido_por, definido_nome, definido_em)              -- ficha do processo (vale no escritório)
datajud_cache(numero_processo, situacao, dados_json, consultado_em, tentado_em, erro)  -- DataJud (v1.11)
```

Uma publicação pode ser de vários advogados; por isso o vínculo fica em
`perfil_publicacao`, com os campos pessoais (lida, favorita, nota).

## 5. API REST do backend

O contrato completo (rotas, objetos JSON, erros) está em **[API.md](../API.md)** — é a fonte da verdade entre backend e app.
