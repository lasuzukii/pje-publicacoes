import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/estagiarios.dart';
import '../../core/tema.dart';
import '../../features/sessao/sessao_controller.dart';
import '../../core/raios.dart';

/// "Escolha seu estagiário": prévia, desenho e cor principal. O nome é fixo
/// ("Digníssimo Estagiário" / "Digníssima Estagiária").
class MontarEstagiario extends StatefulWidget {
  const MontarEstagiario({
    super.key,
    required this.valor,
    required this.aoMudar,
    this.mostrarDesenho = true,
    this.mostrarCor = true,
  });

  /// Personalização: só o desenho. Cadastro do advogado: só a cor.
  final bool mostrarDesenho;
  final bool mostrarCor;

  final Estagiario valor;
  final ValueChanged<Estagiario> aoMudar;

  @override
  State<MontarEstagiario> createState() => _MontarEstagiarioState();
}

class _MontarEstagiarioState extends State<MontarEstagiario> {
  void _mudar(Estagiario e) => widget.aoMudar(e);

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final e = widget.valor;
    final rotulo = tema.textTheme.titleSmall?.copyWith(
      fontWeight: FontWeight.w700,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (widget.mostrarDesenho) ...[
          _Previa(estagiario: e),
          const SizedBox(height: 16),
          const SizedBox(height: 12),
          Text('Desenho', style: rotulo),
          const SizedBox(height: 8),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              for (final i in IconeEstagiario.todos)
                _OpcaoRedonda(
                  chave: 'estagiario-icone-${i.id}',
                  rotulo: i.descricao,
                  marcado: i.id == e.icone.id,
                  corMarca: e.cor,
                  tamanho: 64,
                  aoTocar: () => _mudar(e.copyWith(icone: i)),
                  child: DesenhoEstagiario(icone: i, tom: e.tom, tamanho: 64),
                ),
            ],
          ),
          const SizedBox(height: 16),
        ],
        if (widget.mostrarCor) ...[
          Text('Cor deste advogado', style: rotulo),
          const SizedBox(height: 2),
          Text(
            'Cada advogado tem a sua cor: ela muda o app e o e-mail do resumo, '
            'e mostra que você trocou de advogado.',
            style: tema.textTheme.bodySmall?.copyWith(
              color: tema.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final c in CorEstagiario.todas)
                _OpcaoRedonda(
                  chave: 'estagiario-cor-${c.id}',
                  rotulo: 'Cor ${c.nome}',
                  marcado: c.id == e.corPrincipal.id,
                  corMarca: c.cor,
                  tamanho: 40,
                  dica: c.nome,
                  aoTocar: () => _mudar(e.copyWith(corPrincipal: c)),
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: c.cor,
                      shape: BoxShape.circle,
                    ),
                    child: c.id == e.corPrincipal.id
                        ? const Icon(Icons.check, color: Colors.white, size: 20)
                        : const SizedBox.expand(),
                  ),
                ),
            ],
          ),
        ],
      ],
    );
  }
}

/// Como o estagiário vai aparecer: rosto, nome e uma fala.
class _Previa extends StatelessWidget {
  const _Previa({required this.estagiario});
  final Estagiario estagiario;

  @override
  Widget build(BuildContext context) {
    final e = estagiario;
    final tema = Theme.of(context);
    final fixas = CoresFixas.de(context);
    final artigo = e.feminino ? 'a' : 'o';
    return Container(
      key: const Key('estagiario-previa'),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: fixas.cartao,
        borderRadius: Raios.bGrande,
        border: Border.all(color: fixas.borda),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          RostoEstagiario(e, tamanho: 56),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  e.titulo,
                  style: tema.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 6),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: e.cor,
                    borderRadius: BorderRadius.only(
                      topLeft: Radius.circular(Raios.pequeno),
                      topRight: Radius.circular(Raios.grande),
                      bottomLeft: Radius.circular(Raios.grande),
                      bottomRight: Radius.circular(Raios.grande),
                    ),
                  ),
                  child: Text(
                    'Muito prazer, chefe. Eu sou $artigo ${e.nome} e vou '
                    'ler o Diário por você todo dia.',
                    style: tema.textTheme.bodyMedium?.copyWith(
                      color: Colors.white,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Opção redonda (desenho ou cor) com anel quando marcada. Área de toque ≥ 48 px.
class _OpcaoRedonda extends StatelessWidget {
  const _OpcaoRedonda({
    required this.chave,
    required this.rotulo,
    required this.marcado,
    required this.corMarca,
    required this.tamanho,
    required this.aoTocar,
    required this.child,
    this.dica,
  });

  final String chave;
  final String rotulo;
  final bool marcado;
  final Color corMarca;
  final double tamanho;
  final VoidCallback aoTocar;
  final Widget child;
  final String? dica;

  @override
  Widget build(BuildContext context) {
    final fixas = CoresFixas.de(context);
    final lado = tamanho + 10 < 48 ? 48.0 : tamanho + 10;
    Widget w = Semantics(
      inMutuallyExclusiveGroup: true,
      checked: marcado,
      button: true,
      label: rotulo,
      excludeSemantics: true,
      child: InkResponse(
        key: Key(chave),
        onTap: aoTocar,
        radius: lado / 2,
        child: SizedBox.square(
          dimension: lado,
          child: Center(
            child: Container(
              padding: const EdgeInsets.all(3),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(
                  color: marcado ? corMarca : fixas.borda,
                  width: marcado ? 3 : 1,
                ),
              ),
              child: SizedBox.square(dimension: tamanho - 4, child: child),
            ),
          ),
        ),
      ),
    );
    if (dica != null) w = Tooltip(message: dica!, child: w);
    return w;
  }
}

/// Foto do estagiário (menu lateral e Últimas 24h). Tocar mostra a foto
/// grande com o nome; o desenho e a cor mudam só no Perfil, aba
/// Personalização.
class FotoEstagiario extends StatelessWidget {
  const FotoEstagiario({super.key, this.tamanho = 48});
  final double tamanho;

  static Future<void> ampliar(BuildContext context) {
    final e = context.read<SessaoController>().estagiario;
    return showDialog<void>(
      context: context,
      builder: (ctx) => Dialog(
        key: const Key('foto-estagiario-grande'),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 28, 24, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              RostoEstagiario(e, tamanho: 220),
              const SizedBox(height: 16),
              Text(
                e.nome,
                textAlign: TextAlign.center,
                style: Theme.of(ctx).textTheme.headlineSmall
                    ?.copyWith(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 8),
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Fechar'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final e = context.watch<SessaoController>().estagiario;
    return Tooltip(
      message: e.titulo,
      child: Semantics(
        button: true,
        label: '${e.titulo}. Toque para ver a foto.',
        excludeSemantics: true,
        child: InkResponse(
          key: const Key('foto-estagiario'),
          onTap: () => ampliar(context),
          radius: tamanho / 2 + 6,
          child: SizedBox.square(
            dimension: tamanho < 48 ? 48 : tamanho,
            child: Center(child: RostoEstagiario(e, tamanho: tamanho)),
          ),
        ),
      ),
    );
  }
}
