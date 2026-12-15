# Arquitetura

Detalhes: `docs/ARQUITETURA.md` (leia por seção).

- App Flutter → backend FastAPI no EC2 sa-east-1 (IP 52.67.160.198) → API do Comunica PJe. O backend existe porque o PJe só responde a IPs brasileiros; ele guarda o histórico e roda o resumo das 07:00 com o app fechado.
- Login: Amazon Cognito (`Authorization: Bearer id_token`); os dados ficam no SQLite do servidor. Infra AWS: `docs/LOGIN-AWS.md`.
- Dados no servidor: `/var/lib/pje-app/pje.db` + anexos em `/var/lib/pje-app/anexos`. Backup às 03:30 (Brasília): local por 14 dias (`deploy/backup.sh`, `pje-backup.timer`) e no S3 por 60 dias.
- No aparelho: cache das publicações dos últimos 90 dias (até 1.000) e de todas as salvas.
- Deploy: só a partir de `main`. A dona cola no servidor `sudo bash /opt/pje-app/src/deploy/atualizar.sh` (puxa `main` e o branch `web-build`, roda `deploy/instalar.sh`, que é idempotente). Agentes não têm SSH. Validação no servidor: `deploy/validar.sh`.
- Outros: `deploy/` (scripts do servidor), `design/` (gerador dos estagiários).
