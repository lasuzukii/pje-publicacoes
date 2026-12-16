# Arquitetura: segurança, implantação e testes

> Seções 7, 8 e 9. Índice: [API.md](../API.md).

## 7. Segurança e privacidade (protótipo)
- Chave única `APP_API_KEY` no `.env` do servidor; o app guarda a chave no aparelho.
- O servidor só guarda dados públicos do DJEN + perfis criados pelo usuário.
- v1.0 usa HTTP no IP do servidor. **Próximo passo recomendado:** domínio + HTTPS (Let's Encrypt) e login por usuário.

## 8. Implantação
- `deploy/instalar.sh`: instala Python, cria usuário de serviço, ambiente virtual, `.env`, serviço `systemd` (`pje-backend`) e `nginx` na porta 80 repassando `/api` para o backend.
- Atualizações: o mesmo script, que é idempotente.
- `.exe`: GitHub Actions (máquina Windows) compila `flutter build windows` e publica um `.zip` com o `.exe` e as DLLs.

## 9. Testes
- Backend: `pytest` com respostas reais simuladas (fixtures JSON no formato do PJe) — cliente, sincronização, deduplicação, busca FTS, resumo, agendador, autenticação.
- App: testes de widget simulando o uso real (primeiro acesso, criar perfil, buscar por texto, filtrar por data, marcar lida, busca ao vivo, mensagens de erro), testes de usabilidade em 4 tamanhos de tela (320 px a 1366 px), texto ampliado, estados de carregando/vazio/erro e diretrizes de acessibilidade (alvos de toque, rótulos, contraste). `test/integracao/` roda o fluxo completo contra o backend real (`PJE_FONTE=fixtures`).
- Validação real: `deploy/validar.sh` roda no servidor e confere a busca de verdade no PJe.
