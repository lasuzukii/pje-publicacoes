/// Arquivo guardado no aparelho por "Baixar" (sem a aba de compartilhar).
class ArquivoBaixado {
  const ArquivoBaixado(this.onde, {this.abrir});

  /// Onde ficou, para mostrar ("Downloads/arquivo.pdf" ou o caminho).
  final String onde;

  /// Abre o arquivo no app padrão do aparelho (null quando não dá).
  final Future<bool> Function()? abrir;
}
