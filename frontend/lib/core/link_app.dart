/// "Abrir no app" do e-mail aponta para `<APP_URL>/#/publicacao/<id>`
/// (docs/API.md). Devolve o id da publicação nesse endereço, ou null.
int? publicacaoNoEndereco(Uri endereco) {
  final m = RegExp(r'^/?publicacao/(\d+)/?$').firstMatch(endereco.fragment);
  return m == null ? null : int.tryParse(m.group(1)!);
}
