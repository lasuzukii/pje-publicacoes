// Peças visuais do detalhe da publicação.
import 'package:material_ui/material_ui.dart';

import '../../core/tema.dart';
import '../../core/texto_formatado.dart';
import '../../data/models/publicacao.dart';

/// Ações sempre à mão, no rodapé, cada uma numa área igual e centralizada:
/// Exportar, Abrir no site e Salvar.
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
              AcaoDetalhe(
                chave: 'detalhe-compartilhar',
                icone: Icons.ios_share,
                rotulo: 'Exportar',
                aoTocar: aoCompartilhar,
              ),
              if (aoAbrir != null)
                AcaoDetalhe(
                  chave: 'detalhe-abrir',
                  icone: Icons.link,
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
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Icon(icone, color: c, size: 22),
                const SizedBox(height: 2),
                Text(
                  rotulo,
                  textAlign: TextAlign.center,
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
    // Título em cima e valor embaixo: no celular o valor usa a largura toda.
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            rotulo,
            style: tema.textTheme.labelLarge?.copyWith(
              color: tema.colorScheme.primary,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 2),
          SelectableText(valor, style: tema.textTheme.bodyLarge),
        ],
      ),
    );
  }
}

/// Texto da publicação com a formatação do original: parágrafos, negrito,
/// itálico, alinhamento, recuo e listas. Dá para selecionar e copiar.
class TextoPublicacao extends StatelessWidget {
  const TextoPublicacao(this.publicacao, {super.key});
  final Publicacao publicacao;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final estilo = tema.textTheme.bodyLarge?.copyWith(height: 1.55);
    final tamanho = estilo?.fontSize ?? 16;
    final blocos = publicacao.texto.isEmpty && publicacao.textoHtml.isEmpty
        ? [
            const Bloco([Trecho('(sem texto)')]),
          ]
        : blocosDaPublicacao(publicacao.textoHtml, publicacao.texto);
    return SelectionArea(
      child: Column(
        key: const Key('detalhe-texto'),
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final b in blocos)
            if (b.vazio && b.marcador == null)
              SizedBox(height: tamanho * .6)
            else
              Padding(
                padding: EdgeInsets.only(
                  left: b.margem * tamanho,
                  bottom: b.titulo ? tamanho * .4 : tamanho * .7,
                ),
                child: _bloco(b, estilo, tamanho),
              ),
        ],
      ),
    );
  }

  Widget _bloco(Bloco b, TextStyle? estilo, double tamanho) {
    final recuo = b.recuo > 0 ? '\u2003' * b.recuo.round() : '';
    final texto = Text.rich(
      TextSpan(
        style: b.titulo
            ? estilo?.copyWith(fontWeight: FontWeight.w700)
            : estilo,
        children: [
          if (recuo.isNotEmpty) TextSpan(text: recuo),
          for (final t in b.trechos)
            TextSpan(
              text: t.texto,
              style: TextStyle(
                fontWeight: t.negrito ? FontWeight.w700 : null,
                fontStyle: t.italico ? FontStyle.italic : null,
                decoration: t.sublinhado ? TextDecoration.underline : null,
              ),
            ),
        ],
      ),
      textAlign: switch (b.alinhamento) {
        Alinhamento.centro => TextAlign.center,
        Alinhamento.direita => TextAlign.right,
        Alinhamento.justificado => TextAlign.justify,
        Alinhamento.esquerda => TextAlign.start,
      },
    );
    final m = b.marcador;
    if (m == null) return texto;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: tamanho * 1.6,
          child: Text(m, style: estilo),
        ),
        Expanded(child: texto),
      ],
    );
  }
}

/// Aba que abre e fecha no fim da publicação (partes, advogados, detalhes).
/// Começa fechada: processos com dezenas de partes não empurram o resto.
class SecaoExpansivel extends StatelessWidget {
  const SecaoExpansivel({
    super.key,
    required this.titulo,
    required this.filhos,
    this.icone,
  });

  final String titulo;
  final List<Widget> filhos;
  final IconData? icone;

  @override
  Widget build(BuildContext context) {
    if (filhos.isEmpty) return const SizedBox.shrink();
    final tema = Theme.of(context);
    return Card(
      elevation: 0,
      margin: const EdgeInsets.only(top: 8),
      color: CoresFixas.de(context).cartao,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: CoresFixas.de(context).borda),
      ),
      clipBehavior: Clip.antiAlias,
      // Sem chave pelo título: o título muda ao acompanhar um cliente
      // ("Cliente" vira "Cliente: Fulano") e a seção fecharia sozinha.
      child: ExpansionTile(
        leading: icone == null
            ? null
            : Icon(icone, color: tema.colorScheme.primary),
        // Na cor do estagiário, como os outros títulos da publicação.
        title: Text(
          titulo,
          style: tema.textTheme.titleSmall?.copyWith(
            color: tema.colorScheme.primary,
            fontWeight: FontWeight.w700,
          ),
        ),
        iconColor: tema.colorScheme.primary,
        collapsedIconColor: tema.colorScheme.primary,
        shape: const Border(),
        collapsedShape: const Border(),
        childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
        expandedCrossAxisAlignment: CrossAxisAlignment.start,
        children: filhos,
      ),
    );
  }
}
