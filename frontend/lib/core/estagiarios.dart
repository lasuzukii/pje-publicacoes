import 'package:flutter/widgets.dart';

/// Desenho do estagiário (estilo giz). Ids iguais aos do servidor
/// (docs/API.md, "Estagiários").
class IconeEstagiario {
  const IconeEstagiario(this.id, this.descricao, {this.feminino = false});

  /// Valor do campo `estagiario_icone`.
  final String id;

  /// Para leitores de tela: "Cabelo penteado de lado e óculos quadrados".
  final String descricao;

  /// Só decide "sua estagiária" em vez de "seu estagiário".
  final bool feminino;

  String get arquivo => 'assets/estagiarios/estagiario-$id.png';

  static const penteado = IconeEstagiario(
    'penteado',
    'Cabelo penteado de lado e óculos quadrados',
  );
  static const coque = IconeEstagiario(
    'coque',
    'Coque e óculos redondos',
    feminino: true,
  );
  static const cachos = IconeEstagiario('cachos', 'Cabelo cacheado e crachá');
  static const chanel = IconeEstagiario(
    'chanel',
    'Cabelo chanel ruivo e sardas',
    feminino: true,
  );
  static const careca = IconeEstagiario(
    'careca',
    'Careca com barba grisalha e gravata-borboleta',
  );

  static const todos = [penteado, coque, cachos, chanel, careca];
  static const padrao = penteado;

  static IconeEstagiario porId(String? id) =>
      todos.firstWhere((i) => i.id == id, orElse: () => padrao);
}

/// Cor principal do app e do e-mail. Texto branco sobre [cor] passa de 4,5:1.
class CorEstagiario {
  const CorEstagiario(this.id, this.nome, this.cor, this.tom);

  /// Valor do campo `estagiario_cor`.
  final String id;
  final String nome;
  final Color cor;

  /// Fundo claro da mesma cor (círculo do desenho, balões, destaques suaves).
  final Color tom;

  static const marinho = CorEstagiario(
    'marinho',
    'Marinho',
    Color(0xFF1E3A6E),
    Color(0xFFE3E9F5),
  );
  static const vinho = CorEstagiario(
    'vinho',
    'Vinho',
    Color(0xFF7A2340),
    Color(0xFFF6E4EA),
  );
  static const verde = CorEstagiario(
    'verde',
    'Verde',
    Color(0xFF2E6B4F),
    Color(0xFFE2F0E8),
  );
  static const petroleo = CorEstagiario(
    'petroleo',
    'Petróleo',
    Color(0xFF0F6670),
    Color(0xFFDDF0F1),
  );
  static const ameixa = CorEstagiario(
    'ameixa',
    'Ameixa',
    Color(0xFF5B3F8C),
    Color(0xFFECE6F5),
  );
  static const grafite = CorEstagiario(
    'grafite',
    'Grafite',
    Color(0xFF3F4654),
    Color(0xFFE8EAEE),
  );
  static const terracota = CorEstagiario(
    'terracota',
    'Terracota',
    Color(0xFF9A3F1F),
    Color(0xFFF7E5DD),
  );
  static const oliva = CorEstagiario(
    'oliva',
    'Oliva',
    Color(0xFF545A1C),
    Color(0xFFEEEFDC),
  );

  static const todas = [
    marinho,
    vinho,
    verde,
    petroleo,
    ameixa,
    grafite,
    terracota,
    oliva,
  ];
  static const padrao = marinho;

  static CorEstagiario porId(String? id) =>
      todas.firstWhere((c) => c.id == id, orElse: () => padrao);
}

/// O estagiário que o usuário montou: nome, desenho e cor.
@immutable
class Estagiario {
  const Estagiario({
    this.nome = nomePadrao,
    this.icone = IconeEstagiario.padrao,
    this.corPrincipal = CorEstagiario.padrao,
  });

  /// Nome de exemplo (em cinza no campo) e padrão quando fica vazio.
  static const nomePadrao = 'Pedro';
  static const tamanhoMaximoNome = 30;
  static const padrao = Estagiario();

  final String nome;
  final IconeEstagiario icone;
  final CorEstagiario corPrincipal;

  /// Monta a partir dos campos da API; valores vazios ou desconhecidos viram o padrão.
  factory Estagiario.daApi({String? nome, String? icone, String? cor}) =>
      Estagiario(
        nome: limparNome(nome),
        icone: IconeEstagiario.porId(icone),
        corPrincipal: CorEstagiario.porId(cor),
      );

  /// Tira espaços, corta em 30 caracteres; vazio vira "Pedro".
  static String limparNome(String? nome) {
    final n = (nome ?? '').trim().replaceAll(RegExp(r'\s+'), ' ');
    if (n.isEmpty) return nomePadrao;
    return n.length > tamanhoMaximoNome
        ? n.substring(0, tamanhoMaximoNome).trimRight()
        : n;
  }

  Color get cor => corPrincipal.cor;
  Color get tom => corPrincipal.tom;
  bool get feminino => icone.feminino;

  /// "seu estagiário" / "sua estagiária".
  String get seuEstagiario => feminino ? 'sua estagiária' : 'seu estagiário';

  Estagiario copyWith({
    String? nome,
    IconeEstagiario? icone,
    CorEstagiario? corPrincipal,
  }) => Estagiario(
    nome: nome ?? this.nome,
    icone: icone ?? this.icone,
    corPrincipal: corPrincipal ?? this.corPrincipal,
  );

  @override
  bool operator ==(Object other) =>
      other is Estagiario &&
      other.nome == nome &&
      other.icone.id == icone.id &&
      other.corPrincipal.id == corPrincipal.id;

  @override
  int get hashCode => Object.hash(nome, icone.id, corPrincipal.id);
}

/// Rosto do estagiário: o desenho a giz sobre um círculo no fundo claro da cor.
class RostoEstagiario extends StatelessWidget {
  const RostoEstagiario(this.estagiario, {super.key, this.tamanho = 48});
  final Estagiario estagiario;
  final double tamanho;

  @override
  Widget build(BuildContext context) => DesenhoEstagiario(
    icone: estagiario.icone,
    tom: estagiario.tom,
    tamanho: tamanho,
  );
}

/// Um desenho sobre o círculo de fundo (usado também na escolha do desenho).
class DesenhoEstagiario extends StatelessWidget {
  const DesenhoEstagiario({
    super.key,
    required this.icone,
    required this.tom,
    this.tamanho = 48,
  });
  final IconeEstagiario icone;
  final Color tom;
  final double tamanho;

  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: tamanho,
    child: DecoratedBox(
      decoration: BoxDecoration(color: tom, shape: BoxShape.circle),
      child: Image.asset(
        icone.arquivo,
        width: tamanho,
        height: tamanho,
        excludeFromSemantics: true,
        filterQuality: FilterQuality.medium,
        errorBuilder: (_, _, _) => const SizedBox.shrink(),
      ),
    ),
  );
}
