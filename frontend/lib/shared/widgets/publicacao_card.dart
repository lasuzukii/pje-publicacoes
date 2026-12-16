import '../../core/categorias.dart';

import 'package:material_ui/material_ui.dart';

import '../../core/formatos.dart';
import '../../core/prazo_para.dart';
import '../../core/prazos.dart';
import '../../data/models/pasta.dart';
import '../../data/models/perfil.dart';
import '../../features/sessao/sessao_controller.dart';

import 'package:provider/provider.dart';

import '../../core/tema.dart';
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
    this.marcada,
    this.aoMarcar,
  });

  final Publicacao publicacao;
  final VoidCallback aoTocar;

  /// Mostra "nova" (não faz sentido na busca sem perfil).
  final bool mostrarEstado;

  /// Botão extra à direita (ex.: salvar).
  final Widget? acao;

  /// Aberta no painel ao lado (computador).
  final bool selecionado;

  /// Seleção de várias: `null` fora do modo de seleção; `true`/`false`
  /// mostra a caixinha e o toque passa a marcar/desmarcar.
  final bool? marcada;

  /// Marca/desmarca (também ao segurar o dedo no cartão).
  final VoidCallback? aoMarcar;

  @override
  Widget build(BuildContext context) {
    final p = publicacao;
    final tema = Theme.of(context);
    final cores = tema.colorScheme;
    final fixas = CoresFixas.de(context);
    final nova = mostrarEstado && p.salva && !p.lida;
    final destaque = encontrarDestaque(p.texto);
    final etiquetas = p.pastas.isEmpty
        ? const <Pasta>[]
        : [
            for (final x in context.select<SessaoController, List<Pasta>>(
              (s) => s.pastas,
            ))
              if (p.pastas.contains(x.id)) x,
          ];
    final textoSelo = destaque == null ? null : textoDoSelo(p, destaque);
    // Para quem é o prazo: só faz sentido com prazo/audiência calculado.
    final perfis = context.select<SessaoController, List<Perfil>>(
      (s) => s.perfis,
    );
    final paraInfo = prazoDe(p) == null ? null : paraQuemEhOPrazo(p, perfis);
    final paraQuem = paraInfo?.resumo ?? '';
    final advogados = context.select<SessaoController, (String, String)>((s) {
      // "Todos os advogados": o nome do advogado de quem é o item
      final dono = s.advogadoDoItem(p);
      if (dono != null) return (dono, dono);
      final a = s.advogadosDaPublicacao(p);
      return (a.rotulo, a.nomes.join('\n'));
    });
    final deQuem = advogados.$1;
    final data = dataAmigavel(p.dataDisponibilizacao);
    final emSelecao = marcada != null;
    final realce = selecionado || marcada == true;

    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
      color: realce ? cores.primaryContainer : fixas.cartao,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(
          color: realce ? cores.primary : fixas.borda,
          width: realce ? 2 : 1,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: Semantics(
        button: true,
        selected: selecionado || marcada == true,
        label: [
          if (marcada == true) 'Selecionada',
          if (nova) 'Nova',
          p.categoria.nome,
          if (p.tipoDocumento.isNotEmpty) p.tipoDocumento,
          if (etiquetas.isNotEmpty) etiquetas.map((x) => x.nome).join(', '),
          ?textoSelo,
          if (destaque != null && (prazoDe(p)?.confirmado ?? false))
            'Prazo confirmado',
          if (paraQuem.isNotEmpty) 'Para $paraQuem',
          if (p.classe.isNotEmpty) p.classe,
          '${p.tribunal}, processo ${p.processo}',
          if (deQuem.isNotEmpty) advogados.$2.replaceAll('\n', ', '),
          data,
        ].join('. '),
        excludeSemantics: false,
        child: InkWell(
          onTap: emSelecao
              ? aoMarcar
              : () => PainelDetalhe.tocarCartao(context, aoTocar),
          onLongPress: aoMarcar,
          child: Padding(
            padding: EdgeInsets.fromLTRB(emSelecao ? 4 : 16, 12, 8, 12),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (emSelecao)
                  Checkbox(
                    key: Key('marcar-${p.id}'),
                    value: marcada,
                    onChanged: (_) => aoMarcar?.call(),
                  ),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          if (nova) ...[
                            Container(
                              key: const Key('marca-nova'),
                              width: 9,
                              height: 9,
                              decoration: BoxDecoration(
                                color: cores.primary,
                                shape: BoxShape.circle,
                              ),
                            ),
                            const SizedBox(width: 8),
                          ],
                          EtiquetaCategoria(p.categoria),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              p.tipoDocumento,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: tema.textTheme.titleSmall?.copyWith(
                                fontWeight: nova
                                    ? FontWeight.w700
                                    : FontWeight.w600,
                              ),
                            ),
                          ),
                          if (p.nota.isNotEmpty) ...[
                            const SizedBox(width: 6),
                            Icon(
                              Icons.sticky_note_2_outlined,
                              size: 16,
                              color: cores.onSurfaceVariant,
                              semanticLabel: 'Tem anotação',
                            ),
                          ],
                        ],
                      ),
                      if (etiquetas.isNotEmpty) ...[
                        const SizedBox(height: 6),
                        Wrap(
                          spacing: 4,
                          runSpacing: 4,
                          children: [
                            for (final x in etiquetas) EtiquetaPasta(x),
                          ],
                        ),
                      ],
                      if (destaque != null) ...[
                        const SizedBox(height: 8),
                        SeloDestaque(
                          destaque,
                          texto: textoSelo,
                          confirmado:
                              destaque.tipo != TipoDestaque.audiencia &&
                              (prazoDe(p)?.confirmado ?? false),
                          historico: switch (prazoDe(p)) {
                            final pr? => historicoDoPrazo(
                              pr,
                              context.select<SessaoController, String?>(
                                (s) => s.conta?.eu.id,
                              ),
                            ),
                            null => '',
                          },
                        ),
                        if (paraInfo != null && paraQuem.isNotEmpty) ...[
                          const SizedBox(height: 4),
                          ParaQuemCartao(paraInfo),
                        ],
                      ],
                      const SizedBox(height: 6),
                      Text(
                        data,
                        key: const Key('cartao-data'),
                        style: tema.textTheme.labelMedium?.copyWith(
                          color: cores.onSurfaceVariant,
                        ),
                      ),
                      if (p.classe.isNotEmpty) ...[
                        const SizedBox(height: 4),
                        Text(
                          p.classe,
                          key: const Key('cartao-classe'),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: tema.textTheme.bodyLarge?.copyWith(
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ],
                      const SizedBox(height: 2),
                      Text(
                        '${p.tribunal} · ${p.processo}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: tema.textTheme.bodySmall?.copyWith(
                          color: cores.onSurfaceVariant,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                      if (deQuem.isNotEmpty) ...[
                        const SizedBox(height: 4),
                        // "Você e +2": ao passar o mouse (ou segurar), a
                        // lista dos nomes, um embaixo do outro.
                        Tooltip(
                          message: advogados.$2,
                          waitDuration: const Duration(milliseconds: 250),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.person_outline,
                                size: 14,
                                color: cores.primary,
                              ),
                              const SizedBox(width: 4),
                              Flexible(
                                child: Text(
                                  deQuem,
                                  key: const Key('cartao-advogado'),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: tema.textTheme.labelMedium?.copyWith(
                                    color: cores.primary,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                if (!emSelecao) ?acao,
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Selo âmbar "Prazo: 15 dias" / "Audiência: 20/01/2027 às 14h".
class SeloDestaque extends StatelessWidget {
  const SeloDestaque(
    this.destaque, {
    super.key,
    this.grande = false,
    this.texto,
    this.confirmado = false,
    this.historico = '',
  });
  final Destaque destaque;
  final bool grande;

  /// Prazo conferido por alguém: mostra a bolinha verde.
  final bool confirmado;

  /// Quem definiu/confirmou e quando (dica da bolinha).
  final String historico;

  /// Troca o texto (ex.: "Prazo até 28/12 (aprox.)" nas listas).
  final String? texto;

  @override
  Widget build(BuildContext context) {
    final fixas = CoresFixas.de(context);
    final estilo =
        (grande
                ? Theme.of(context).textTheme.titleSmall
                : Theme.of(context).textTheme.labelLarge)
            ?.copyWith(color: fixas.prazoTexto, fontWeight: FontWeight.w700);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: fixas.prazoFundo,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            destaque.tipo == TipoDestaque.audiencia
                ? Icons.event_outlined
                : Icons.schedule,
            size: grande ? 18 : 15,
            color: fixas.prazoTexto,
          ),
          const SizedBox(width: 6),
          Flexible(child: Text(texto ?? destaque.rotulo, style: estilo)),
          if (confirmado) ...[
            const SizedBox(width: 6),
            BolinhaConfirmado(
              tamanho: grande ? 12 : 10,
              mensagem: historico.isEmpty ? null : historico,
            ),
          ],
        ],
      ),
    );
  }
}

/// Verde do prazo confirmado, o mesmo em todo lugar (lista, detalhe,
/// calendário, PDF).
const corConfirmado = Color(0xFF1E9E4A);

/// Bolinha verde: o prazo foi conferido e marcado como certo.
class BolinhaConfirmado extends StatelessWidget {
  const BolinhaConfirmado({
    super.key,
    this.tamanho = 10,
    this.contorno,
    this.mensagem,
  });
  final double tamanho;

  /// Dica ao passar o mouse ou segurar o dedo (quem confirmou e quando).
  final String? mensagem;

  /// Contorno (para aparecer sobre fundo colorido).
  final Color? contorno;

  @override
  Widget build(BuildContext context) => Tooltip(
    message: mensagem ?? 'Prazo confirmado',
    child: Semantics(
      label: 'Prazo confirmado',
      child: Container(
        key: const Key('bolinha-confirmado'),
        width: tamanho,
        height: tamanho,
        decoration: BoxDecoration(
          color: corConfirmado,
          shape: BoxShape.circle,
          border: Border.all(
            color: contorno ?? Colors.white,
            width: tamanho >= 12 ? 2 : 1.5,
          ),
        ),
      ),
    ),
  );
}

/// Etiqueta com o nome da pasta onde a publicação foi salva
/// (ex.: "Audiência", "Citação"), com a cor da pasta.
class EtiquetaPasta extends StatelessWidget {
  const EtiquetaPasta(this.pasta, {super.key});
  final Pasta pasta;

  @override
  Widget build(BuildContext context) {
    final cores = Theme.of(context).colorScheme;
    final cor = pasta.corComoColor ?? cores.primary;
    return Container(
      key: Key('etiqueta-pasta-${pasta.id}'),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: Color.alphaBlend(cor.withValues(alpha: 0.14), cores.surface),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: cor.withValues(alpha: 0.5)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.label, size: 12, color: cor),
          const SizedBox(width: 4),
          Flexible(
            child: Text(
              pasta.nome,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.labelMedium?.copyWith(
                color: cores.onSurface,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Etiqueta da categoria (Intimação, Citação...), cheia e com a cor dela,
/// para não confundir com as pastas (contorno).
class EtiquetaCategoria extends StatelessWidget {
  const EtiquetaCategoria(this.categoria, {super.key, this.grande = false});
  final Categoria categoria;
  final bool grande;

  @override
  Widget build(BuildContext context) {
    final estilo =
        (grande
                ? Theme.of(context).textTheme.labelLarge
                : Theme.of(context).textTheme.labelMedium)
            ?.copyWith(color: Colors.white, fontWeight: FontWeight.w700);
    return Container(
      key: Key('categoria-${categoria.id}'),
      padding: EdgeInsets.symmetric(horizontal: grande ? 10 : 8, vertical: 2),
      decoration: BoxDecoration(
        color: categoria.cor,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(categoria.nome, maxLines: 1, style: estilo),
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
  return 'Prazo até $data${pr.estimada && !pr.confirmado ? ' (aprox.)' : ''}';
}

/// "Para: ..." no cartão: até 3 partes e um "+N" que abre a lista toda
/// (e "ver menos" para fechar), sem abrir o detalhe.
class ParaQuemCartao extends StatefulWidget {
  const ParaQuemCartao(this.info, {super.key});
  final PrazoPara info;

  @override
  State<ParaQuemCartao> createState() => _ParaQuemCartaoState();
}

class _ParaQuemCartaoState extends State<ParaQuemCartao> {
  bool _aberto = false;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final info = widget.info;
    final estilo = tema.textTheme.bodyMedium?.copyWith(
      fontWeight: FontWeight.w600,
    );
    final escondidas = info.escondidas;
    if (info.indefinido) {
      // Sem saber de quem é: diz isso e deixa ver quem o Diário intimou.
      return Wrap(
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 6,
        children: [
          Text(
            _aberto
                ? 'Intimadas: ${info.todas}'
                : 'Para: ${PrazoPara.textoIndefinido}',
            key: const Key('cartao-prazo-para'),
            style: estilo,
          ),
          _botao(
            tema,
            _aberto ? 'ver menos' : 'ver as ${info.partes.length} intimadas',
            _aberto
                ? 'Ver menos'
                : 'Ver as ${info.partes.length} partes intimadas',
          ),
        ],
      );
    }
    if (escondidas == 0) {
      return Text(
        'Para: ${info.resumo}',
        key: const Key('cartao-prazo-para'),
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        style: estilo,
      );
    }
    final curto = info.primeiras.map((x) => x.descricao).join(', ');
    return Wrap(
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 6,
      children: [
        Text(
          _aberto ? 'Para: ${info.todas}' : 'Para: $curto',
          key: const Key('cartao-prazo-para'),
          style: estilo,
        ),
        _botao(
          tema,
          _aberto ? 'ver menos' : '+$escondidas',
          _aberto ? 'Ver menos' : 'Ver todas as ${info.partes.length} partes',
        ),
      ],
    );
  }

  Widget _botao(ThemeData tema, String texto, String rotulo) => Semantics(
    button: true,
    label: rotulo,
    excludeSemantics: true,
    child: InkWell(
      key: const Key('cartao-prazo-para-mais'),
      borderRadius: BorderRadius.circular(8),
      onTap: () => setState(() => _aberto = !_aberto),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
        child: Text(
          texto,
          style: tema.textTheme.labelLarge?.copyWith(
            color: tema.colorScheme.primary,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
    ),
  );
}
