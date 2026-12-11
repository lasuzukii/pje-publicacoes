import 'package:material_ui/material_ui.dart';

import '../../core/formatos.dart';
import '../../core/prazos.dart';
import '../../core/rotulos.dart';
import '../../core/tema.dart';
import '../../core/texto.dart';
import '../../data/models/publicacao.dart';
import '../painel_detalhe.dart';

/// Cartão de uma publicação nas listas (resumo, histórico, busca).
///
/// Ordem de leitura: tipo do ato, prazo/audiência (se o texto tiver),
/// partes, tribunal e nº do processo, começo do texto.
class PublicacaoCard extends StatelessWidget {
  const PublicacaoCard({
    super.key,
    required this.publicacao,
    required this.aoTocar,
    this.mostrarEstado = true,
    this.acao,
    this.selecionado = false,
  });

  final Publicacao publicacao;
  final VoidCallback aoTocar;

  /// Mostra "nova" (não faz sentido na busca sem perfil).
  final bool mostrarEstado;

  /// Botão extra à direita (ex.: salvar).
  final Widget? acao;

  /// Aberta no painel ao lado (computador).
  final bool selecionado;

  @override
  Widget build(BuildContext context) {
    final p = publicacao;
    final tema = Theme.of(context);
    final cores = tema.colorScheme;
    final fixas = CoresFixas.de(context);
    final nova = mostrarEstado && p.salva && !p.lida;
    final partes =
        p.destinatarios.map((d) => nomeProprio(d.nome)).join(' × ');
    final destaque = encontrarDestaque(p.texto);
    final rotulos = rotulosDe(p);
    final textoSelo = destaque == null ? null : textoDoSelo(p, destaque);
    final data = dataAmigavel(p.dataDisponibilizacao);

    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
      color: selecionado ? cores.primaryContainer : fixas.cartao,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(
            color: selecionado ? cores.primary : fixas.borda,
            width: selecionado ? 2 : 1),
      ),
      clipBehavior: Clip.antiAlias,
      child: Semantics(
        button: true,
        selected: selecionado,
        label: [
          if (nova) 'Nova',
          if (rotulos.isNotEmpty) rotulos.map((r) => r.nome).join(', ') else p.titulo,
          ?textoSelo,
          if (partes.isNotEmpty) partes,
          '${p.tribunal}, processo ${p.processo}',
          data,
        ].join('. '),
        excludeSemantics: false,
        child: InkWell(
          onTap: () => PainelDetalhe.tocarCartao(context, aoTocar),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 8, 12),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Expanded(
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(children: [
                        if (nova) ...[
                          Container(
                            key: const Key('marca-nova'),
                            width: 9,
                            height: 9,
                            decoration: BoxDecoration(
                                color: cores.primary, shape: BoxShape.circle),
                          ),
                          const SizedBox(width: 8),
                        ],
                        Expanded(
                          child: rotulos.isEmpty
                              ? Text(p.titulo,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: tema.textTheme.titleSmall?.copyWith(
                                      fontWeight: nova
                                          ? FontWeight.w700
                                          : FontWeight.w600))
                              : Wrap(spacing: 4, runSpacing: 4, children: [
                                  for (final r in rotulos)
                                    EtiquetaRotulo(r, forte: nova),
                                ]),
                        ),
                        const SizedBox(width: 8),
                        if (p.nota.isNotEmpty) ...[
                          Icon(Icons.sticky_note_2_outlined,
                              size: 16,
                              color: cores.onSurfaceVariant,
                              semanticLabel: 'Tem anotação'),
                          const SizedBox(width: 6),
                        ],
                        Text(data,
                            style: tema.textTheme.labelMedium
                                ?.copyWith(color: cores.onSurfaceVariant)),
                      ]),
                      if (destaque != null) ...[
                        const SizedBox(height: 8),
                        SeloDestaque(destaque, texto: textoSelo),
                      ],
                      if (partes.isNotEmpty) ...[
                        const SizedBox(height: 8),
                        Text(partes,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: tema.textTheme.bodyLarge
                                ?.copyWith(fontWeight: FontWeight.w500)),
                      ] else
                        const SizedBox(height: 6),
                      Text('${p.tribunal} · ${p.processo}',
                          style: tema.textTheme.bodySmall?.copyWith(
                              color: cores.onSurfaceVariant,
                              fontFeatures: const [
                                FontFeature.tabularFigures()
                              ])),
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

/// Selo âmbar "Prazo: 15 dias" / "Audiência: 20/01/2027 às 14h".
class SeloDestaque extends StatelessWidget {
  const SeloDestaque(this.destaque, {super.key, this.grande = false, this.texto});
  final Destaque destaque;
  final bool grande;

  /// Troca o texto (ex.: "Prazo até 28/12 (aprox.)" nas listas).
  final String? texto;

  @override
  Widget build(BuildContext context) {
    final fixas = CoresFixas.de(context);
    final estilo = (grande
            ? Theme.of(context).textTheme.titleSmall
            : Theme.of(context).textTheme.labelLarge)
        ?.copyWith(color: fixas.prazoTexto, fontWeight: FontWeight.w700);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
          color: fixas.prazoFundo, borderRadius: BorderRadius.circular(8)),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(
            destaque.tipo == TipoDestaque.audiencia
                ? Icons.event_outlined
                : Icons.schedule,
            size: grande ? 18 : 15,
            color: fixas.prazoTexto),
        const SizedBox(width: 6),
        Flexible(child: Text(texto ?? destaque.rotulo, style: estilo)),
      ]),
    );
  }
}

/// Etiqueta de tipo ("Audiência", "Citação"...), na cor do estagiário.
class EtiquetaRotulo extends StatelessWidget {
  const EtiquetaRotulo(this.rotulo, {super.key, this.forte = false});
  final RotuloPublicacao rotulo;
  final bool forte;

  @override
  Widget build(BuildContext context) {
    final cores = Theme.of(context).colorScheme;
    return Container(
      key: Key('rotulo-${rotulo.id}'),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: cores.primaryContainer,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(rotulo.nome,
          style: Theme.of(context).textTheme.labelMedium?.copyWith(
              color: cores.onPrimaryContainer,
              fontWeight: forte ? FontWeight.w800 : FontWeight.w600)),
    );
  }
}

/// Texto do selo nas listas: a data do prazo (sem os dias, que ficam no
/// detalhe) ou a audiência com data e hora.
String textoDoSelo(Publicacao p, Destaque d) {
  if (d.tipo == TipoDestaque.audiencia) return d.rotulo;
  final pr = prazoDe(p);
  if (pr == null) return d.rotulo;
  final hoje = DateTime.now();
  final data = pr.data.year == hoje.year
      ? '${pr.data.day.toString().padLeft(2, '0')}/${pr.data.month.toString().padLeft(2, '0')}'
      : dataCurta(pr.data);
  return 'Prazo até $data${pr.estimada ? ' (aprox.)' : ''}';
}
