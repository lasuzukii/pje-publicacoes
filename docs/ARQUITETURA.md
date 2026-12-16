# Arquitetura — Digníssimo Estagiário (v1.0)

> Nome do app: **Digníssimo Estagiário**. "PJe" se refere só à fonte dos dados (Comunica PJe / DJEN, do CNJ).

## 1. Objetivo

Ajudar advogados a acompanhar as comunicações processuais publicadas no
Comunica PJe / DJEN (https://comunica.pje.jus.br/), com:

1. **Resumo diário pela manhã** com as publicações destinadas ao advogado.
2. **Busca por datas** e **por texto/título** (número do processo, nome da parte, palavra do texto).
3. **Perfil** que guarda automaticamente tudo que sai com o nome/OAB do advogado.
4. Extras sugeridos: marcar como lida, favoritar, anotações, filtro por tribunal,
   link para a publicação original e contagem de "novas".

## 2. Visão geral

```
 ┌──────────────────────────────┐        HTTPS/HTTP + X-API-Key        ┌──────────────────────────────────────┐
 │  App Flutter (um só código)  │ ───────────────────────────────────▶ │  Backend FastAPI (EC2 sa-east-1, BR)  │
 │  Windows .exe · Web ·        │ ◀─────────────────────────────────── │  - API REST /api/...                  │
 │  Android · iOS               │               JSON                   │  - SQLite + busca FTS5                │
 └──────────────────────────────┘                                      │  - Agendador do resumo diário (07:00) │
                                                                       │  - E-mail (SMTP, opcional)            │
                                                                       └──────────────┬───────────────────────┘
                                                                                      │ HTTPS (só aceita IP do Brasil)
                                                                                      ▼
                                                                       comunicaapi.pje.jus.br/api/v1/comunicacao
                                                         (e api-publica.datajud.cnj.jus.br: dados do processo, v1.11)
```

**Por que um backend no meio?** A API do PJe só responde a IPs brasileiros. O
servidor em São Paulo (sa-east-1) faz as consultas, guarda o histórico de cada
perfil e roda o resumo da manhã mesmo com o app fechado. Assim o app funciona
igual em qualquer lugar e em qualquer aparelho.

**Por que Flutter?** Um único código gera Web, Android, iOS e Windows (.exe).

## Onde achar cada assunto (leia só o arquivo do assunto)

| Assunto | Arquivo |
|---|---|
| Seção 3.1 (backend/). | [arquitetura/backend.md](arquitetura/backend.md) |
| Seção 3.2 (frontend/). | [arquitetura/app.md](arquitetura/app.md) |
| Seções 4 e 5. | [arquitetura/dados-e-api.md](arquitetura/dados-e-api.md) |
| Seção 6 (fluxos F1 a F5, 6.1 e 6.2). | [arquitetura/fluxos-e-dados-locais.md](arquitetura/fluxos-e-dados-locais.md) |
| Seções 7, 8 e 9. | [arquitetura/seguranca-implantacao-testes.md](arquitetura/seguranca-implantacao-testes.md) |
| Resumo; o passo a passo está em docs/LOGIN-AWS.md. | [arquitetura/login-e-backup-aws.md](arquitetura/login-e-backup-aws.md) |
| Contrato da API | [API.md](API.md) |
