import '../data/models/perfil.dart';
import 'formatos.dart';
import 'texto.dart';

/// Textos na voz do estagiário. Ele varia o tratamento (doutor, chefe,
/// patrão), com
/// educação e sem gírias. Erros e prazos: clareza antes de graça.
abstract final class Voz {
  /// Tratamento do perfil atual. O [SessaoController] atualiza ao trocar de
  /// perfil; as falas escritas com "doutor" e "patrão" passam por [tratar].
  static Tratamento tratamento = Tratamento.doutor;

  static final _doutor = RegExp(r'\b([Dd])outor\b');

  /// Ajusta a fala ao tratamento: "doutor" vira "doutora" e "patrão" vira
  /// "patroa" quando o perfil pediu "doutora".
  static String tratar(String fala) {
    if (tratamento == Tratamento.doutor) return fala;
    return fala
        .replaceAllMapped(_doutor, (m) => '${m[1]}outora')
        .replaceAll('patrão', 'patroa')
        .replaceAll('Patrão', 'Patroa');
  }

  /// "Olá, doutora Maria." (o mesmo a qualquer hora).
  static String saudacao(String primeiroNome) {
    final n = nomeProprio(primeiroNome.trim());
    final t = tratamento.name;
    return n.isEmpty ? 'Olá, $t.' : 'Olá, $t $n.';
  }

  /// Frase-resumo da tela Hoje.
  static String resumo({
    required int total,
    required int novas,
    required int comDestaque,
    bool outroDia = false,
    int achadasNoCadastro = 0,
  }) {
    if (total == 0 && achadasNoCadastro > 0 && !outroDia) {
      // Primeiro dia: o cadastro já trouxe os últimos 30 dias.
      return 'Achei ${plural(achadasNoCadastro, 'publicação', 'publicações')} '
          'nos últimos 30 dias. Veja em Buscar.';
    }
    if (total == 0) {
      return outroDia
          ? 'Nada saiu no Diário neste dia.'
          : 'Nada novo nas últimas 24h. Fico de olho e aviso.';
    }
    final quando = outroDia ? 'neste dia' : 'nas últimas 24h';
    final partes = <String>[
      'Separei ${plural(total, 'publicação', 'publicações')} $quando.',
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

  static const confiraNoTexto =
      'Encontrei isto no texto, doutor. '
      'Confira antes de contar o prazo.';

  static const nadaNoGuardado =
      'Não achei nada no que já separei. Quer que eu procure no Diário oficial?';
  static const nadaNaBusca =
      'O Diário não trouxe nada com esses dados, patrão. Tente outro período ou tribunal.';
}
