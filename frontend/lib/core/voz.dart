import 'formatos.dart';
import 'texto.dart';

/// Textos na voz do estagiário. Ele trata o usuário como "chefe", com
/// educação e sem gírias. Erros e prazos: clareza antes de graça.
abstract final class Voz {
  /// "Olá, doutor Maria." (o mesmo a qualquer hora).
  static String saudacao(String primeiroNome) {
    final n = nomeProprio(primeiroNome.trim());
    return n.isEmpty ? 'Olá, doutor.' : 'Olá, doutor $n.';
  }

  /// Frase-resumo da tela Hoje.
  static String resumo(
      {required int total,
      required int novas,
      required int comDestaque,
      bool outroDia = false}) {
    if (total == 0) {
      return outroDia
          ? 'Nada saiu no Diário neste dia.'
          : 'Nada novo no Diário hoje. Fico de olho e aviso.';
    }
    final quando = outroDia ? 'neste dia' : 'para hoje';
    final partes = <String>[
      'Separei ${plural(total, 'publicação', 'publicações')} $quando.'
    ];
    final extras = <String>[
      if (novas > 0)
        novas == total
            ? (total == 1 ? 'É nova' : 'Todas são novas')
            : (novas == 1 ? '1 é nova' : '$novas são novas'),
      if (comDestaque > 0)
        comDestaque == 1
            ? '1 tem prazo ou audiência'
            : '$comDestaque têm prazo ou audiência',
    ];
    if (extras.isNotEmpty) {
      partes.add('${extras.join(' e ')}.');
    }
    return partes.join(' ');
  }

  static const confiraNoTexto = 'Encontrei isto no texto, chefe. '
      'Confira antes de contar o prazo.';

  // Buscar (no que já está guardado) x Geral (ao vivo no Diário oficial).
  static const subtituloPublicacoes = 'Procuro no que eu já separei para você, '
      'chefe. Funciona sem internet. Para procurar em todo o Diário, use Geral.';
  static const subtituloBusca = 'Procuro em todo o Diário oficial, de qualquer '
      'advogado ou parte, chefe. Precisa de internet; só fica guardado o que '
      'você salvar.';
  static const nadaNoGuardado =
      'Não achei nada no que já separei. Quer que eu procure no Diário oficial?';
  static const nadaNaBusca =
      'O Diário não trouxe nada com esses dados, chefe. Tente outro período ou tribunal.';
}
