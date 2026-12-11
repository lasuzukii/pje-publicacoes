import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/erros.dart';
import '../../core/estagiarios.dart';
import '../../core/tema.dart';
import '../../features/sessao/sessao_controller.dart';
import 'estados.dart';

/// Lista dos 5 estagiários para escolher, com a fala do escolhido embaixo.
class EscolhaEstagiario extends StatelessWidget {
  const EscolhaEstagiario(
      {super.key, required this.escolhido, required this.aoEscolher});

  final Estagiario escolhido;
  final ValueChanged<Estagiario> aoEscolher;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final fixas = CoresFixas.de(context);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      for (final e in Estagiario.todos) ...[
        _Opcao(
          estagiario: e,
          marcado: e.id == escolhido.id,
          aoTocar: () => aoEscolher(e),
        ),
        const SizedBox(height: 8),
      ],
      const SizedBox(height: 4),
      Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: fixas.cartao,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: fixas.borda),
        ),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          RostoEstagiario(escolhido, tamanho: 36),
          const SizedBox(width: 10),
          Expanded(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: escolhido.tom,
                borderRadius: const BorderRadius.only(
                  topLeft: Radius.circular(4),
                  topRight: Radius.circular(14),
                  bottomLeft: Radius.circular(14),
                  bottomRight: Radius.circular(14),
                ),
              ),
              child: Text(escolhido.apresentacao,
                  style: tema.textTheme.bodyMedium
                      ?.copyWith(color: const Color(0xFF1B2A4A))),
            ),
          ),
        ]),
      ),
    ]);
  }
}

class _Opcao extends StatelessWidget {
  const _Opcao(
      {required this.estagiario, required this.marcado, required this.aoTocar});
  final Estagiario estagiario;
  final bool marcado;
  final VoidCallback aoTocar;

  @override
  Widget build(BuildContext context) {
    final e = estagiario;
    final tema = Theme.of(context);
    final fixas = CoresFixas.de(context);
    final escuro = tema.brightness == Brightness.dark;
    return Semantics(
      inMutuallyExclusiveGroup: true,
      checked: marcado,
      button: true,
      label: '${e.nome}, ${e.jeito}, cor ${e.nomeDaCor}',
      excludeSemantics: true,
      child: Material(
        color: marcado && !escuro ? e.tom : fixas.cartao,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(
              color: marcado ? e.cor : fixas.borda, width: marcado ? 2 : 1),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          key: Key('estagiario-${e.id}'),
          onTap: aoTocar,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 68),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              child: Row(children: [
                RostoEstagiario(e, tamanho: 48),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(e.nome,
                            style: tema.textTheme.titleMedium
                                ?.copyWith(fontWeight: FontWeight.w700)),
                        Text(e.jeito,
                            style: tema.textTheme.bodySmall?.copyWith(
                                color: tema.colorScheme.onSurfaceVariant)),
                      ]),
                ),
                Container(
                  width: 14,
                  height: 14,
                  decoration:
                      BoxDecoration(color: e.cor, shape: BoxShape.circle),
                ),
                const SizedBox(width: 6),
                Text(e.nomeDaCor, style: tema.textTheme.labelMedium),
                if (marcado) ...[
                  const SizedBox(width: 8),
                  Icon(Icons.check_circle, color: e.cor, size: 22),
                ],
              ]),
            ),
          ),
        ),
      ),
    );
  }
}

/// Tela "Trocar de estagiário" (aberta pelo Perfil).
class EscolherEstagiarioPage extends StatefulWidget {
  const EscolherEstagiarioPage({super.key});

  @override
  State<EscolherEstagiarioPage> createState() => _EscolherEstagiarioPageState();
}

class _EscolherEstagiarioPageState extends State<EscolherEstagiarioPage> {
  late Estagiario _escolhido = context.read<SessaoController>().estagiario;
  bool _salvando = false;

  Future<void> _contratar() async {
    final sessao = context.read<SessaoController>();
    final nav = Navigator.of(context);
    setState(() => _salvando = true);
    try {
      await sessao.escolherEstagiario(_escolhido);
      if (!mounted) return;
      mostrarAviso(context,
          '${_escolhido.nome} assumiu. Às suas ordens, chefe.');
      nav.pop();
    } on ApiException catch (e) {
      if (mounted) mostrarAviso(context, e.mensagem, erro: true);
    } finally {
      if (mounted) setState(() => _salvando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Seu estagiário')),
      body: LarguraLimitada(
        largura: 560,
        child: ListView(padding: const EdgeInsets.all(16), children: [
          Text('Quem vai cuidar das suas publicações, chefe?',
              style: tema.textTheme.headlineSmall),
          const SizedBox(height: 6),
          Text('Cada estagiário tem seu jeito e sua cor. A cor vale para o app '
              'e para o e-mail do resumo.'),
          const SizedBox(height: 16),
          EscolhaEstagiario(
            escolhido: _escolhido,
            aoEscolher: (e) => setState(() => _escolhido = e),
          ),
          const SizedBox(height: 16),
          FilledButton(
            key: const Key('estagiario-contratar'),
            style: FilledButton.styleFrom(
              backgroundColor: _escolhido.cor,
              foregroundColor: Colors.white,
              minimumSize: const Size.fromHeight(48),
            ),
            onPressed: _salvando ? null : _contratar,
            child: Text('Contratar ${_escolhido.nome}'),
          ),
        ]),
      ),
    );
  }
}
