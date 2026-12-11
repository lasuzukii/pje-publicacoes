# Digníssimo Estagiário (app Flutter)

Um só código para **Windows (.exe), Web, Android e iOS**. Arquitetura e
regras em [`docs/ARQUITETURA.md`](../docs/ARQUITETURA.md); contrato com o
servidor em [`docs/API.md`](../docs/API.md). Fonte dos dados: Comunica PJe / DJEN.

## Rodar
```bash
flutter pub get
flutter run -d chrome          # ou: windows, android, ios
```
Na primeira abertura, a tela **Configuração** já vem com o servidor
`http://52.67.160.198`; informe a chave de acesso e toque em **Testar e conectar**.
Para conhecer o app sem servidor, toque em **Usar modo demonstração** (dados fictícios).

Opções de compilação:
```bash
flutter build windows --dart-define=PJE_SERVIDOR=http://outro-servidor --dart-define=PJE_CHAVE=...
```

## Testes
```bash
flutter analyze
flutter test                   # unidade + widget + usabilidade + PDF + offline (sem rede)
```
Contra o backend de verdade, com os dados de exemplo:
```bash
cd ../backend && PJE_FONTE=fixtures APP_API_KEY=dev-chave AGENDADOR_ATIVO=0 uvicorn app.main:app --port 8000
cd ../frontend && PJE_API_URL=http://localhost:8000 PJE_API_CHAVE=dev-chave flutter test test/integracao
```

## Telas
- **Hoje**: resumo do dia (total, novas), atualizar no PJe, ver outro dia, marcar todas como lidas, enviar por e-mail, baixar PDF do resumo.
- **Publicações**: histórico guardado; busca por palavra (sem diferenciar acento), nº do processo ou parte; filtros de período, tribunal, não lidas e salvas; baixar PDF da lista.
- **Salvas**: publicações salvas organizadas em pastas (criar, renomear, mudar cor, apagar); "Sem pasta"; PDF de cada pasta.
- **Buscar no PJe**: busca ao vivo por nome, OAB/UF, parte, processo, tribunal, período e palavra; salvar resultado (e escolher pastas).
- **Detalhe**: texto completo, partes, advogados, salvar em pastas, marcar lida/não lida, anotação, copiar nº do processo, baixar PDF, abrir no PJe.
- **Perfil**: dados do advogado, sincronizar 7/30/60/90 dias, enviar e-mail de teste, trocar/criar/excluir perfil, configuração do servidor.

## Sem internet
O app guarda no aparelho o perfil, o último resumo e as publicações dos últimos
90 dias (mais as salvas de qualquer data). Sem conexão aparece a faixa
"Sem conexão, mostrando dados salvos em …": dá para buscar, ler, gerar PDF e
marcar lida/salva/nota; essas alterações são enviadas quando a conexão volta.
Busca no PJe e Atualizar precisam de internet.
