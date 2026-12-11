import 'package:flutter/widgets.dart';

/// O personagem que trabalha para o usuário. Cada um tem jeito, cor e frases.
/// A lista e as cores são as mesmas do servidor (docs/API.md, "Estagiários").
class Estagiario {
  const Estagiario({
    required this.id,
    required this.nome,
    required this.jeito,
    required this.nomeDaCor,
    required this.cor,
    required this.tom,
    required this.apresentacao,
    required this.bomDia,
  });

  /// Valor do campo `estagiario` na API.
  final String id;
  final String nome;

  /// "O caprichoso", "A meticulosa"...
  final String jeito;
  final String nomeDaCor;

  /// Cor principal do app quando este estagiário é o escolhido.
  final Color cor;

  /// Fundo claro da mesma cor (balões, destaques suaves).
  final Color tom;

  /// Como ele se apresenta na escolha.
  final String apresentacao;

  /// Complemento da saudação na tela Hoje.
  final String bomDia;

  String get arquivo => 'assets/estagiarios/estagiario-$id.png';

  /// "seu estagiário" / "sua estagiária".
  String get seuEstagiario => feminino ? 'sua estagiária' : 'seu estagiário';
  bool get feminino => id == 'beatriz' || id == 'helena';

  static const padrao = otavio;

  static const otavio = Estagiario(
    id: 'otavio',
    nome: 'Otávio',
    jeito: 'O caprichoso',
    nomeDaCor: 'Marinho',
    cor: Color(0xFF1E3A6E),
    tom: Color(0xFFE3E9F5),
    apresentacao: 'Bom dia, chefe. Confiro o Diário todo dia e deixo tudo em ordem.',
    bomDia: 'Conferi o Diário.',
  );
  static const beatriz = Estagiario(
    id: 'beatriz',
    nome: 'Beatriz',
    jeito: 'A meticulosa',
    nomeDaCor: 'Vinho',
    cor: Color(0xFF7A2340),
    tom: Color(0xFFF6E4EA),
    apresentacao: 'Chefe, eu leio tudo duas vezes. Nenhum prazo escapa.',
    bomDia: 'Li tudo duas vezes.',
  );
  static const caio = Estagiario(
    id: 'caio',
    nome: 'Caio',
    jeito: 'O esforçado',
    nomeDaCor: 'Verde',
    cor: Color(0xFF2E6B4F),
    tom: Color(0xFFE2F0E8),
    apresentacao: 'Chefe! Chego cedo, passo o café e já leio o Diário.',
    bomDia: 'Já passei o café e li o Diário.',
  );
  static const helena = Estagiario(
    id: 'helena',
    nome: 'Helena',
    jeito: 'A ágil',
    nomeDaCor: 'Petróleo',
    cor: Color(0xFF0F6670),
    tom: Color(0xFFDDF0F1),
    apresentacao: 'Chefe, o resumo fica pronto antes do seu café.',
    bomDia: 'O resumo já está pronto.',
  );
  static const joaquim = Estagiario(
    id: 'joaquim',
    nome: 'Joaquim',
    jeito: 'O veterano do 12º semestre',
    nomeDaCor: 'Ameixa',
    cor: Color(0xFF5B3F8C),
    tom: Color(0xFFECE6F5),
    apresentacao: 'Às suas ordens, chefe. Já vi de tudo nesse Diário.',
    bomDia: 'Já vi de tudo nesse Diário.',
  );

  static const todos = [otavio, beatriz, caio, helena, joaquim];

  /// Valor desconhecido ou vazio → [padrao].
  static Estagiario porId(String? id) =>
      todos.firstWhere((e) => e.id == id, orElse: () => padrao);
}

/// Rosto do estagiário, num círculo (desenho a giz, PNG 384 px).
class RostoEstagiario extends StatelessWidget {
  const RostoEstagiario(this.estagiario, {super.key, this.tamanho = 48});
  final Estagiario estagiario;
  final double tamanho;

  @override
  Widget build(BuildContext context) => SizedBox.square(
        dimension: tamanho,
        child: Image.asset(
          estagiario.arquivo,
          width: tamanho,
          height: tamanho,
          excludeFromSemantics: true,
          filterQuality: FilterQuality.medium,
          errorBuilder: (_, _, _) => DecoratedBox(
            decoration:
                BoxDecoration(color: estagiario.tom, shape: BoxShape.circle),
          ),
        ),
      );
}
