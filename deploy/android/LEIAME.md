# Assinatura do app Android

`debug.keystore` é a chave fixa usada pelo CI para assinar o `.apk` (o Flutter assina o build de
release com a chave de debug, em `~/.android/debug.keystore`). Usar sempre a mesma chave permite
que cada nova versão instale **por cima** da anterior.

- Senha: `android`, alias `androiddebugkey` (padrão do Android).
- Serve para distribuição direta (.apk). Para publicar na Play Store, gere uma chave de upload
  própria, guarde-a nos *secrets* do repositório e configure `signingConfigs.release`.
- Não apague nem troque este arquivo: quem tem o app instalado precisaria desinstalar.
