# Arquitetura: fluxos, divisão do trabalho e dados locais

> Seção 6 (fluxos F1 a F5, 6.1 e 6.2). Índice: [API.md](../API.md).

## 6. Fluxos (verificados)

### F1. Primeiro acesso
1. App abre → não há servidor salvo → tela **Configuração** (URL já preenchida com o servidor, campo da chave).
2. "Testar conexão" chama `/api/saude` e depois `/api/perfis` (valida a chave).
   - Erro de rede → mensagem "Servidor fora do ar ou endereço errado".
   - 401 → "Chave de acesso incorreta".
3. Sem perfis → tela **Novo perfil** (nome, OAB, UF, e-mail opcional).
4. Ao salvar, backend cria o perfil e já roda a 1ª sincronização (últimos 30 dias).
5. App vai para **Resumo de hoje**.
✔ Verificado: cada passo tem estado de carregando, erro com "tentar de novo", e não há beco sem saída (sempre dá para voltar à Configuração).

### F2. Resumo diário (automático, 07:00 Brasília)
1. Agendador acorda às 07:00 (America/Sao_Paulo).
2. Para cada perfil: sincroniza os últimos 3 dias (pega publicações que entraram atrasadas).
3. Monta o resumo: publicações com data de hoje + as "novas" achadas desde o último resumo.
4. Grava em `resumos`; se o perfil tem e-mail e SMTP está configurado, envia o e-mail.
5. No app, a tela inicial mostra o resumo e um selo com o número de não lidas.
✔ Verificado: se o servidor reiniciar depois das 07:00, ao subir ele roda o resumo atrasado do dia (não perde o dia). Falha de um perfil não impede os outros. Rodar duas vezes no mesmo dia não duplica (resumo é único por perfil+data).

### F3. Busca no histórico (por data e por texto)
1. Aba **Buscar** (no que já foi separado) → campo de busca + período (De/Até) + tribunal + "só não lidas".
2. Backend usa FTS5 (`q`) — acha palavras do texto, número do processo (com ou sem pontuação), órgão e classe. Sem `q`, lista por data.
3. Resultado paginado, mais recentes primeiro; tocar abre o **Detalhe** (texto limpo, marcar lida, favoritar, nota, abrir no PJe, copiar nº do processo).
✔ Verificado: período inválido (De > Até) é bloqueado no app; busca vazia lista tudo; termos com acento funcionam (FTS5 `unicode61 remove_diacritics`).

### F4. Busca ao vivo no PJe (a "busca do site")
1. Aba **Geral** (todo o Diário, ao vivo): nome do advogado, OAB/UF, nº do processo, tribunal, período, texto.
2. Backend chama a API do PJe com esses filtros (exige pelo menos um filtro de pessoa/processo **ou** período de no máximo 31 dias, para não sobrecarregar).
3. Filtro de texto aplicado no servidor sobre o conteúdo devolvido (a API pública não tem busca por palavra).
4. Cada resultado pode ser **salvo no perfil**.
✔ Verificado: erro 429 (muitas consultas) → backend espera e tenta de novo; se continuar, o app mostra "O PJe pediu para esperar, tente em instantes". Sem IP brasileiro → mensagem clara.

### F5. Sincronizar manualmente
O app lê o Diário sozinho (ao abrir, trocar de perfil ou voltar para o app; no máximo a cada 30 min por perfil), sem
botão de atualizar. Arrastar a lista para baixo em Últimas 24h/Buscar → `POST /sincronizar` → mostra "X novas publicações".

## 6.1 Divisão do trabalho

- `backend/` + `deploy/` + `.github/workflows/`: backend, servidor EC2, CI e .exe.
- `frontend/`: app Flutter.
- O contrato `docs/API.md` não muda sem combinar dos dois lados. Para testar o app sem PJe, rode o backend com `PJE_FONTE=fixtures` (usa `backend/tests/fixtures/`).

## 6.2 Onde ficam os dados e o que funciona sem internet
- **Servidor (fonte da verdade):** SQLite em `/var/lib/pje-app/pje.db` no EC2. Backup diário às 03:30 (Brasília) do banco e
  dos anexos (`/var/lib/pje-app/anexos`, sem o cache de PDFs originais) em `/var/lib/pje-app/backups/` (últimos 14 dias, `deploy/backup.sh`, timer `pje-backup.timer`).
- **Aparelho:** endereço do servidor, chave e uma cópia local (cache) do perfil, do último resumo, das publicações dos últimos 60 dias (até 1.000, as mais recentes; as mais antigas saem do aparelho, mas continuam no servidor) e de todas as salvas, de qualquer data.
- **Retenção no servidor:** o que está em **Salvas** fica para sempre, e também o que tem nota, anotação ou anexo e as publicações de processos e clientes acompanhados. O resto sai depois de 60 dias (na rotina das 07:00): publicações do advogado com `data_disponibilizacao` de mais de 60 dias saem da lista dele, e resultados da busca ao vivo que não estão em nenhum perfil são apagados 60 dias depois de entrar no servidor.
- **Precisa de internet:** sincronizar com o PJe, dados do DataJud na ficha do processo, busca ao vivo, receber resumo/e-mail (o servidor faz sozinho às 07:00).
- **Funciona offline:** ver e buscar nas publicações já baixadas, ler, gerar PDF, marcar lida/favorita/nota (fila enviada quando a conexão volta; depois o app relê contadores e listas). Se o servidor recusar uma alteração da fila (publicação apagada, dado inválido), ela sai da fila e o app avisa; erro do servidor (5xx) fica na fila para a próxima tentativa. Anexar arquivo precisa de internet.
- **E-mail:** configurado no servidor com `sudo bash /opt/pje-app/src/deploy/configurar_email.sh` (SMTP; Gmail com senha de app).
