# Regras de negócio

Fonte da verdade: `docs/API.md` (seções citadas). Aqui só o resumo e onde está no código.

- **Prazos e audiências** (`API.md` › "Destaques de prazo e audiência" e "Publicacao: campos novos"): achados por regex no texto sem acento; audiência tem prioridade; vale a 1ª ocorrência. A data final do prazo é estimada pelo CPC (dias úteis por padrão, feriados nacionais, recesso de 20/12 a 20/01) e sempre marcada "aprox." + "confira no texto". Mudou a regra: suba `VERSAO_PRAZO` em `backend/app/db.py` para o servidor recalcular as guardadas. Código: `backend/app/services/estagiarios.py` e `frontend/lib/core/prazos.dart` (mude os dois juntos).
- **Categorias** (`API.md` › "Categoria"): intimação, citação, notificação, edital, lista de distribuição, pauta, outros; calculadas do `tipo_comunicacao`. O app calcula igual offline (`frontend/lib/core/categorias.dart`).
- **Salvas e pastas** (`API.md` › "Pastas"): perfil nasce sem pastas; nada é salvo automaticamente; só a pessoa cria pastas.
- **Retenção:** publicações do perfil e salvas ficam para sempre no servidor. Resultados da busca ao vivo não salvos são apagados após 30 dias (`DIAS_GUARDAR_BUSCAS` em `services/resumo.py`, rotina das 07:00). Backups: 14 dias no servidor, 60 dias no S3.
- **Sincronização:** 1º acesso pega os últimos 30 dias; o app relê sozinho no máximo a cada 30 min por perfil; busca ao vivo exige filtro de pessoa/processo ou período de até 31 dias.
- **Resumo diário** (07:00 Brasília, `scheduler.py`): sincroniza os últimos 3 dias, junta as de hoje + novas desde o último resumo, um por perfil e data (não duplica); se o servidor subir depois das 07:00, roda o atrasado.
