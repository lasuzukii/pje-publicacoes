/// "Abrir no app" do e-mail aponta para `<APP_URL>/#/publicacao/<id>`
/// (docs/API.md). Devolve o id da publicação nesse endereço, ou null.
int? publicacaoNoEndereco(Uri endereco) {
  final m = RegExp(r'^/?publicacao/(\d+)/?$').firstMatch(endereco.fragment);
  return m == null ? null : int.tryParse(m.group(1)!);
}

/// Link do convite por e-mail: `<APP_URL>/#/convite/<codigo>`. Devolve o
/// código (maiúsculo), ou null.
String? conviteNoEndereco(Uri endereco) {
  final m = RegExp(
    r'^/?convite/([A-Za-z0-9]{4,20})/?$',
  ).firstMatch(endereco.fragment);
  return m?.group(1)!.toUpperCase();
}
