import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/erros.dart';
import '../../core/estagiarios.dart';
import '../../core/tema.dart';
import '../../features/sessao/sessao_controller.dart';
import 'estados.dart';

/// "Monte seu estagiário": prévia, nome, desenho e cor principal.
/// O nome vazio mostra "Pedro" em cinza e vale como Pedro.
class MontarEstagiario extends StatefulWidget {
  const MontarEstagiario({
    super.key,
    required this.valor,
    required this.aoMudar,
  });

  final Estagiario valor;
  final ValueChanged<Estagiario> aoMudar;

  @override
  State<MontarEstagiario> createState() => _MontarEstagiarioState();
}

class _MontarEstagiarioState extends State<MontarEstagiario> {
  late final _nome = TextEditingController(
    text: widget.valor.nome == Estagiario.nomePadrao ? '' : widget.valor.nome,
  );

  @override
  void dispose() {
    _nome.dispose();
    super.dispose();
  }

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
        _Previa(estagiario: e),
        const SizedBox(height: 16),
        TextField(
          key: const Key('estagiario-nome'),
          controller: _nome,
          maxLength: Estagiario.tamanhoMaximoNome,
          textCapitalization: TextCapitalization.words,
          decoration: InputDecoration(
            labelText: 'Nome do estagiário',
            hintText: 'Ex.: ${Estagiario.nomePadrao}',
            floatingLabelBehavior: FloatingLabelBehavior.always,
            helperText:
                'Deixe em branco para ficar com o ${Estagiario.nomePadrao}.',
          ),
          onChanged: (t) => _mudar(e.copyWith(nome: Estagiario.limparNome(t))),
        ),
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
        Text('Cor principal', style: rotulo),
        const SizedBox(height: 2),
        Text(
          'Vale para o app e para o e-mail do resumo.',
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
        borderRadius: BorderRadius.circular(14),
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
                Text.rich(
                  TextSpan(
                    children: [
                      TextSpan(
                        text: e.nome,
                        style: tema.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      TextSpan(
                        text: '  ${_maiuscula(e.seuEstagiario)}',
                        style: tema.textTheme.bodySmall?.copyWith(
                          color: tema.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 6),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: e.tom,
                    borderRadius: const BorderRadius.only(
                      topLeft: Radius.circular(4),
                      topRight: Radius.circular(14),
                      bottomLeft: Radius.circular(14),
                      bottomRight: Radius.circular(14),
                    ),
                  ),
                  child: Text(
                    'Muito prazer, chefe. Eu sou $artigo ${e.nome} e vou ler o '
                    'Diário por você todo dia.',
                    style: tema.textTheme.bodyMedium?.copyWith(
                      color: const Color(0xFF1B2A4A),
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

  static String _maiuscula(String s) =>
      s.isEmpty ? s : s[0].toUpperCase() + s.substring(1);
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

/// Tela "Seu estagiário" (aberta pelo Perfil): muda nome, desenho e cor.
class EscolherEstagiarioPage extends StatefulWidget {
  const EscolherEstagiarioPage({super.key});

  @override
  State<EscolherEstagiarioPage> createState() => _EscolherEstagiarioPageState();
}

class _EscolherEstagiarioPageState extends State<EscolherEstagiarioPage> {
  late Estagiario _valor = context.read<SessaoController>().estagiario;
  bool _salvando = false;

  Future<void> _salvar() async {
    final sessao = context.read<SessaoController>();
    final nav = Navigator.of(context);
    setState(() => _salvando = true);
    try {
      await sessao.escolherEstagiario(_valor);
      if (!mounted) return;
      mostrarAviso(context, '${_valor.nome} às suas ordens, chefe.');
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
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Text(
              'Monte seu estagiário, chefe',
              style: tema.textTheme.headlineSmall,
            ),
            const SizedBox(height: 6),
            const Text(
              'Escolha o nome, o desenho e a cor. Dá para mudar quando '
              'quiser.',
            ),
            const SizedBox(height: 16),
            MontarEstagiario(
              valor: _valor,
              aoMudar: (e) => setState(() => _valor = e),
            ),
            const SizedBox(height: 16),
            FilledButton(
              key: const Key('estagiario-salvar'),
              style: FilledButton.styleFrom(
                backgroundColor: _valor.cor,
                foregroundColor: Colors.white,
                minimumSize: const Size.fromHeight(48),
              ),
              onPressed: _salvando ? null : _salvar,
              child: const Text('Salvar'),
            ),
          ],
        ),
      ),
    );
  }
}

/// Foto do estagiário que abre "Seu estagiário" ao tocar (nome, desenho e cor).
class FotoEstagiarioEditavel extends StatelessWidget {
  const FotoEstagiarioEditavel({super.key, this.tamanho = 48});
  final double tamanho;

  static void abrir(BuildContext context) => Navigator.of(context)
      .push(MaterialPageRoute(builder: (_) => const EscolherEstagiarioPage()));

  @override
  Widget build(BuildContext context) {
    final e = context.watch<SessaoController>().estagiario;
    final tema = Theme.of(context);
    return Tooltip(
      message: 'Editar ${e.nome}',
      child: Semantics(
        button: true,
        label: '${e.nome}, ${e.seuEstagiario}. Toque para editar.',
        excludeSemantics: true,
        child: InkResponse(
          key: const Key('foto-estagiario'),
          onTap: () => abrir(context),
          radius: tamanho / 2 + 6,
          child: SizedBox.square(
            dimension: tamanho < 48 ? 48 : tamanho,
            child: Stack(
              alignment: Alignment.center,
              children: [
                RostoEstagiario(e, tamanho: tamanho),
                Positioned(
                  right: 0,
                  bottom: 0,
                  child: Container(
                    width: 18,
                    height: 18,
                    decoration: BoxDecoration(
                      color: tema.colorScheme.primary,
                      shape: BoxShape.circle,
                      border: Border.all(color: Colors.white, width: 1.5),
                    ),
                    child: const Icon(
                      Icons.edit,
                      size: 10,
                      color: Colors.white,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
