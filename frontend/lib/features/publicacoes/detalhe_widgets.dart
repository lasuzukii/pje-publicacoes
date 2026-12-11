// Peças visuais do detalhe da publicação.
import 'package:material_ui/material_ui.dart';

import '../../core/tema.dart';
import '../../data/models/publicacao.dart';

/// Ações sempre à mão, no rodapé: compartilhar (carta), abrir no site e salvar.
class BarraAcoesDetalhe extends StatelessWidget {
  const BarraAcoesDetalhe({
    super.key,
    required this.aoCompartilhar,
    required this.aoAbrir,
    required this.aoSalvar,
    required this.salva,
  });
  final VoidCallback aoCompartilhar;
  final VoidCallback? aoAbrir;
  final VoidCallback? aoSalvar;
  final bool salva;

  @override
  Widget build(BuildContext context) {
    final fixas = CoresFixas.de(context);
    final cores = Theme.of(context).colorScheme;
    return Material(
      color: fixas.cartao,
      child: SafeArea(
        top: false,
        child: Container(
          decoration: BoxDecoration(
            border: Border(top: BorderSide(color: fixas.borda)),
          ),
          padding: const EdgeInsets.fromLTRB(4, 4, 4, 4),
          child: Row(
            children: [
              // Carta sem legenda: compartilhar PDF ou link.
              SizedBox(
                width: 64,
                child: IconButton(
                  key: const Key('detalhe-compartilhar'),
                  tooltip: 'Compartilhar',
                  iconSize: 26,
                  constraints: const BoxConstraints(
                    minWidth: 56,
                    minHeight: 56,
                  ),
                  icon: const Icon(Icons.mail_outline),
                  onPressed: aoCompartilhar,
                ),
              ),
              if (aoAbrir != null)
                AcaoDetalhe(
                  chave: 'detalhe-abrir',
                  icone: Icons.open_in_new,
                  rotulo: 'Abrir no site',
                  aoTocar: aoAbrir!,
                ),
              if (aoSalvar != null)
                AcaoDetalhe(
                  chave: 'detalhe-salvar',
                  icone: salva ? Icons.bookmark : Icons.bookmark_add_outlined,
                  rotulo: salva ? 'Salva' : 'Salvar',
                  aoTocar: aoSalvar!,
                  cor: cores.primary,
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class AcaoDetalhe extends StatelessWidget {
  const AcaoDetalhe({
    super.key,
    required this.chave,
    required this.icone,
    required this.rotulo,
    required this.aoTocar,
    this.cor,
  });
  final String chave;
  final IconData icone;
  final String rotulo;
  final VoidCallback aoTocar;
  final Color? cor;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final c = cor ?? tema.colorScheme.onSurface;
    return Expanded(
      child: InkWell(
        key: Key(chave),
        onTap: aoTocar,
        borderRadius: BorderRadius.circular(12),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 56),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 2),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icone, color: c, size: 22),
                const SizedBox(height: 2),
                Text(
                  rotulo,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: tema.textTheme.labelSmall?.copyWith(
                    color: c,
                    fontWeight: FontWeight.w600,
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

/// Um anexo da anotação: toque para baixar/abrir; lixeira para tirar.
class LinhaAnexo extends StatelessWidget {
  const LinhaAnexo({
    super.key,
    required this.anexo,
    required this.aoAbrir,
    required this.aoExcluir,
  });
  final Anexo anexo;
  final VoidCallback aoAbrir;
  final VoidCallback aoExcluir;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final fixas = CoresFixas.de(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Material(
        color: fixas.cartao,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(color: fixas.borda),
        ),
        child: ListTile(
          key: ValueKey('anexo-${anexo.id}'),
          dense: true,
          leading: Icon(
            anexo.imagem ? Icons.image_outlined : Icons.description_outlined,
            color: tema.colorScheme.primary,
          ),
          title: Text(anexo.nome, maxLines: 1, overflow: TextOverflow.ellipsis),
          subtitle: Text(anexo.tamanhoLegivel),
          onTap: aoAbrir,
          trailing: IconButton(
            key: ValueKey('anexo-excluir-${anexo.id}'),
            tooltip: 'Tirar anexo',
            icon: const Icon(Icons.delete_outline),
            onPressed: aoExcluir,
          ),
        ),
      ),
    );
  }
}

class EtiquetaDetalhe extends StatelessWidget {
  const EtiquetaDetalhe(this.texto, {super.key, this.fundo, this.frente});
  final String texto;
  final Color? fundo;
  final Color? frente;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: fundo ?? tema.colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        texto,
        style: tema.textTheme.labelMedium?.copyWith(
          fontWeight: FontWeight.w600,
          color: frente ?? tema.colorScheme.onSurface,
        ),
      ),
    );
  }
}

class InfoDetalhe extends StatelessWidget {
  const InfoDetalhe(this.rotulo, this.valor, {super.key});
  final String rotulo;
  final String valor;

  @override
  Widget build(BuildContext context) {
    if (valor.isEmpty) return const SizedBox.shrink();
    final tema = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 92,
            child: Text(
              rotulo,
              style: tema.textTheme.labelMedium?.copyWith(
                color: tema.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
          Expanded(child: Text(valor, style: tema.textTheme.bodyMedium)),
        ],
      ),
    );
  }
}
