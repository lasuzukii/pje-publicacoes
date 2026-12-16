# Arquitetura: login e cópia de segurança na AWS

> Resumo; o passo a passo está em docs/LOGIN-AWS.md. Índice: [API.md](../API.md).

## Login e cópia de segurança na AWS

```
 App ──(1) tela de entrada (Google ou e-mail)──▶ Amazon Cognito (sa-east-1, grátis até 10 mil pessoas/mês)
  │  ◀──(2) id_token (1 h) + refresh_token (90 dias)─┘
  └──(3) Authorization: Bearer id_token ──▶ Backend (EC2) ── confere a assinatura com as chaves do Cognito
                                              │
                                              └── todo dia 03:30: backup do banco + anexos ──▶ S3 (60 dias)
```
Os dados continuam no servidor (SQLite); o Cognito só cuida de quem é a pessoa. Tudo é criado pela pilha
`deploy/aws/dignissimo.yaml`; o passo a passo para a dona do projeto está em `docs/LOGIN-AWS.md`.
