import 'package:material_ui/material_ui.dart';

import '../../core/formatos.dart';
import '../../data/models/publicacao.dart';

/// Cartão de uma publicação nas listas (resumo, histórico, busca).
class PublicacaoCard extends StatelessWidget {
  const PublicacaoCard({
    super.key,
    required this.publicacao,
    required this.aoTocar,
    this.mostrarEstado = true,
    this.acao,
  });

  final Publicacao publicacao;
  final VoidCallback aoTocar;

  /// Mostra "Nova" e a estrela (não faz sentido na busca sem perfil).
  final bool mostrarEstado;

  /// Botão extra à direita (ex.: salvar no perfil).
  final Widget? acao;

  @override
  Widget build(BuildContext context) {
    final p = publicacao;
    final tema = Theme.of(context);
    final cores = tema.colorScheme;
    final nova = mostrarEstado && p.salva && !p.lida;
    final partes = p.destinatarios.map((d) => d.nome).join(' × ');

    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
      elevation: 0,
      color: nova ? cores.primaryContainer.withValues(alpha: .35) : null,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: nova ? cores.primary : cores.outlineVariant),
      ),
      clipBehavior: Clip.antiAlias,
      child: Semantics(
        button: true,
        label: '${nova ? 'Nova. ' : ''}${p.titulo}, ${p.tribunal}, '
            'processo ${p.processo}, ${dataAmigavel(p.dataDisponibilizacao)}',
        excludeSemantics: false,
        child: InkWell(
          onTap: aoTocar,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 8, 12),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Expanded(
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(
                        spacing: 8,
                        runSpacing: 4,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          if (nova) _Selo('Nova', cores.primary, cores.onPrimary),
                          _Selo(p.tribunal, cores.secondaryContainer,
                              cores.onSecondaryContainer),
                          Text(dataAmigavel(p.dataDisponibilizacao),
                              style: tema.textTheme.labelMedium
                                  ?.copyWith(color: cores.onSurfaceVariant)),
                          if (mostrarEstado && p.favorita)
                            Icon(Icons.star, size: 16, color: Colors.amber.shade700,
                                semanticLabel: 'Favorita'),
                          if (p.nota.isNotEmpty)
                            Icon(Icons.sticky_note_2_outlined, size: 16,
                                color: cores.onSurfaceVariant,
                                semanticLabel: 'Tem anotação'),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Text(p.titulo,
                          style: tema.textTheme.titleSmall?.copyWith(
                              fontWeight: nova ? FontWeight.w700 : FontWeight.w600)),
                      Text(p.processo,
                          style: tema.textTheme.bodySmall
                              ?.copyWith(fontFeatures: const [FontFeature.tabularFigures()])),
                      if (partes.isNotEmpty)
                        Text(partes,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: tema.textTheme.bodySmall
                                ?.copyWith(color: cores.onSurfaceVariant)),
                      const SizedBox(height: 6),
                      Text(p.texto,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: tema.textTheme.bodyMedium),
                    ]),
              ),
              ?acao,
            ]),
          ),
        ),
      ),
    );
  }
}

class _Selo extends StatelessWidget {
  const _Selo(this.texto, this.fundo, this.frente);
  final String texto;
  final Color fundo;
  final Color frente;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
        decoration: BoxDecoration(
            color: fundo, borderRadius: BorderRadius.circular(20)),
        child: Text(texto,
            style: Theme.of(context)
                .textTheme
                .labelSmall
                ?.copyWith(color: frente, fontWeight: FontWeight.w600)),
      );
}
