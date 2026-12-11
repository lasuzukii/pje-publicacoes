import 'package:html/dom.dart' as dom;
import 'package:html/parser.dart' as html;

import 'texto.dart';

/// Texto da publicação com a formatação do original (parágrafos, negrito,
/// itálico, alinhamento, recuo, listas). O app e o PDF desenham a partir
/// daqui, para os dois ficarem iguais à publicação.

enum Alinhamento { esquerda, centro, direita, justificado }

/// Pedaço de texto com o mesmo estilo.
class Trecho {
  const Trecho(
    this.texto, {
    this.negrito = false,
    this.italico = false,
    this.sublinhado = false,
  });
  final String texto;
  final bool negrito;
  final bool italico;
  final bool sublinhado;

  @override
  String toString() =>
      '${negrito ? '*' : ''}${italico ? '_' : ''}$texto${italico ? '_' : ''}${negrito ? '*' : ''}';
}

/// Um parágrafo (ou item de lista, ou linha de tabela).
class Bloco {
  const Bloco(
    this.trechos, {
    this.alinhamento = Alinhamento.esquerda,
    this.recuo = 0,
    this.margem = 0,
    this.marcador,
    this.titulo = false,
  });

  final List<Trecho> trechos;
  final Alinhamento alinhamento;

  /// Recuo da primeira linha, em "em" (largura de uma letra M).
  final double recuo;

  /// Margem esquerda do bloco inteiro, em "em" (citações, listas).
  final double margem;

  /// "•" ou "1." nos itens de lista.
  final String? marcador;

  /// Cabeçalho (h1..h6 ou linha curta toda em maiúsculas).
  final bool titulo;

  String get texto => trechos.map((t) => t.texto).join();
  bool get vazio => texto.trim().isEmpty;

  @override
  String toString() =>
      '[$alinhamento r$recuo m$margem${marcador ?? ''}] $trechos';
}

/// Blocos da publicação: do HTML original quando houver, senão do texto.
List<Bloco> blocosDaPublicacao(String textoHtml, String texto) {
  if (RegExp(
    r'<\s*(p|div|br|li|table|h\d)\b',
    caseSensitive: false,
  ).hasMatch(textoHtml)) {
    final b = blocosDoHtml(textoHtml);
    if (b.isNotEmpty) return b;
  }
  return blocosDoTexto(texto);
}

/// Texto sem HTML: cada linha é um parágrafo (blocos muito longos são
/// divididos nas frases que costumam abrir parágrafo).
List<Bloco> blocosDoTexto(String texto) => [
  for (final p in paragrafosDoTexto(corrigirCaixa(texto)))
    Bloco(
      [Trecho(p.texto, negrito: p.titulo)],
      alinhamento: p.titulo ? Alinhamento.esquerda : Alinhamento.justificado,
      recuo: p.titulo || p.item ? 0 : 2,
      titulo: p.titulo,
    ),
];

const _blocosHtml = {
  'p',
  'div',
  'li',
  'tr',
  'blockquote',
  'center',
  'h1',
  'h2',
  'h3',
  'h4',
  'h5',
  'h6',
  'pre',
  'section',
  'article',
  'ul',
  'ol',
  'table',
  'tbody',
  'thead',
  'dd',
  'dt',
};

/// Lê o HTML do PJe e devolve os blocos com o estilo de cada trecho.
List<Bloco> blocosDoHtml(String conteudo) {
  final doc = html.parse(conteudo);
  final leitor = _Leitor();
  final raiz = doc.body ?? doc.documentElement;
  if (raiz == null) return const [];
  leitor.visitar(raiz, const _Estilo(), const _Contexto());
  leitor.fechar();
  // Tira vazios do começo/fim e vazios repetidos (espaçadores).
  final saida = <Bloco>[];
  for (final b in leitor.blocos) {
    if (b.vazio && (saida.isEmpty || saida.last.vazio)) continue;
    saida.add(b);
  }
  while (saida.isNotEmpty && saida.last.vazio) {
    saida.removeLast();
  }
  return saida;
}

class _Estilo {
  const _Estilo({
    this.negrito = false,
    this.italico = false,
    this.sublinhado = false,
  });
  final bool negrito;
  final bool italico;
  final bool sublinhado;

  _Estilo com({bool? negrito, bool? italico, bool? sublinhado}) => _Estilo(
    negrito: negrito ?? this.negrito,
    italico: italico ?? this.italico,
    sublinhado: sublinhado ?? this.sublinhado,
  );
}

class _Contexto {
  const _Contexto({
    this.alinhamento = Alinhamento.esquerda,
    this.margem = 0,
    this.recuo = 0,
    this.lista,
    this.titulo = false,
  });
  final Alinhamento alinhamento;
  final double margem;
  final double recuo;
  final _Lista? lista;
  final bool titulo;
}

class _Lista {
  _Lista(this.numerada);
  final bool numerada;
  int contador = 0;
}

class _Leitor {
  final blocos = <Bloco>[];
  var _trechos = <Trecho>[];
  _Contexto _ctx = const _Contexto();
  String? _marcador;

  void fechar() {
    // Junta espaços nas bordas e entre trechos.
    final limpos = <Trecho>[];
    for (final t in _trechos) {
      var s = t.texto;
      if (limpos.isEmpty) s = s.trimLeft();
      if (limpos.isNotEmpty && limpos.last.texto.endsWith(' ')) {
        s = s.trimLeft();
      }
      if (s.isEmpty) continue;
      limpos.add(
        Trecho(
          s,
          negrito: t.negrito,
          italico: t.italico,
          sublinhado: t.sublinhado,
        ),
      );
    }
    if (limpos.isNotEmpty) {
      final u = limpos.removeLast();
      final s = u.texto.trimRight();
      if (s.isNotEmpty) {
        limpos.add(
          Trecho(
            s,
            negrito: u.negrito,
            italico: u.italico,
            sublinhado: u.sublinhado,
          ),
        );
      }
    }
    if (limpos.isNotEmpty || _trechos.isNotEmpty || _marcador != null) {
      final texto = limpos.map((t) => t.texto).join();
      final letras = texto.replaceAll(RegExp(r'[^A-Za-zÀ-ÿ]'), '');
      final caixaAlta =
          texto.length <= 80 &&
          letras.length >= 3 &&
          letras == letras.toUpperCase();
      blocos.add(
        Bloco(
          limpos,
          alinhamento: _ctx.alinhamento,
          recuo: _ctx.recuo,
          margem: _ctx.margem,
          marcador: _marcador,
          titulo: _ctx.titulo || (caixaAlta && limpos.every((t) => t.negrito)),
        ),
      );
    }
    _trechos = [];
    _marcador = null;
  }

  void visitar(dom.Node no, _Estilo estilo, _Contexto ctx) {
    if (no is dom.Text) {
      final t = corrigirCaixa(
        no.text.replaceAll(' ', ' ').replaceAll(RegExp(r'\s+'), ' '),
      );
      if (t.isEmpty) return;
      _trechos.add(
        Trecho(
          t,
          negrito: estilo.negrito,
          italico: estilo.italico,
          sublinhado: estilo.sublinhado,
        ),
      );
      return;
    }
    if (no is! dom.Element) {
      for (final f in no.nodes) {
        visitar(f, estilo, ctx);
      }
      return;
    }
    final tag = no.localName?.toLowerCase() ?? '';
    if (const {'style', 'script', 'head', 'title'}.contains(tag)) return;
    if (tag == 'br') {
      // Quebra de linha: novo bloco com o mesmo estilo, sem recuo.
      final antes = _ctx;
      fechar();
      _ctx = _Contexto(
        alinhamento: antes.alinhamento,
        margem: antes.margem,
        lista: antes.lista,
        titulo: antes.titulo,
      );
      return;
    }

    final css = _lerCss(no.attributes['style'] ?? '');
    var e = estilo;
    if (const {'b', 'strong', 'th'}.contains(tag) ||
        RegExp(r'^(bold|bolder|[6-9]00)$').hasMatch(css['font-weight'] ?? '')) {
      e = e.com(negrito: true);
    }
    if (css['font-weight'] == 'normal' || css['font-weight'] == '400') {
      e = e.com(negrito: false);
    }
    if (const {'i', 'em', 'cite'}.contains(tag) ||
        css['font-style'] == 'italic') {
      e = e.com(italico: true);
    }
    if (tag == 'u' ||
        (css['text-decoration'] ?? css['text-decoration-line'] ?? '').contains(
          'underline',
        )) {
      e = e.com(sublinhado: true);
    }

    if (!_blocosHtml.contains(tag)) {
      for (final f in no.nodes) {
        visitar(f, e, ctx);
      }
      return;
    }

    // Elemento de bloco: fecha o anterior e abre um novo com o seu estilo.
    fechar();
    final alinhamento =
        _alinhamento(
          css['text-align'] ??
              no.attributes['align'] ??
              (tag == 'center' ? 'center' : ''),
        ) ??
        ctx.alinhamento;
    var margem =
        ctx.margem +
        (_medida(css['margin-left']) ?? 0) +
        (_medida(css['padding-left']) ?? 0);
    if (tag == 'blockquote') margem += 2;
    var lista = ctx.lista;
    if (tag == 'ul' || tag == 'ol') {
      lista = _Lista(tag == 'ol');
      margem += 1.5;
    }
    final novo = _Contexto(
      alinhamento: alinhamento,
      margem: margem,
      recuo: _medida(css['text-indent']) ?? 0,
      lista: lista,
      titulo: ctx.titulo || RegExp(r'^h\d$').hasMatch(tag),
    );
    _ctx = novo;
    if (tag == 'li' && lista != null) {
      lista.contador++;
      _marcador = lista.numerada ? '${lista.contador}.' : '•';
    }
    if (RegExp(r'^h\d$').hasMatch(tag)) e = e.com(negrito: true);
    for (var i = 0; i < no.nodes.length; i++) {
      final f = no.nodes[i];
      // Células de uma linha de tabela ficam separadas por " | ".
      if (tag == 'tr' && f is dom.Element && i > 0 && _trechos.isNotEmpty) {
        _trechos.add(Trecho('  |  ', negrito: e.negrito));
      }
      if (tag == 'tr' && f is dom.Element) {
        for (final c in f.nodes) {
          visitar(c, f.localName == 'th' ? e.com(negrito: true) : e, novo);
        }
        continue;
      }
      visitar(f, e, novo);
    }
    fechar();
    _ctx = ctx;
  }
}

Map<String, String> _lerCss(String estilo) => {
  for (final par in estilo.split(';'))
    if (par.contains(':'))
      par.substring(0, par.indexOf(':')).trim().toLowerCase(): par
          .substring(par.indexOf(':') + 1)
          .trim()
          .toLowerCase(),
};

Alinhamento? _alinhamento(String v) => switch (v.trim().toLowerCase()) {
  'center' => Alinhamento.centro,
  'right' => Alinhamento.direita,
  'justify' => Alinhamento.justificado,
  'left' => Alinhamento.esquerda,
  _ => null,
};

/// "1.5cm", "40px", "2em", "12pt" → em (16 px). Negativo ou inválido → null.
double? _medida(String? v) {
  if (v == null) return null;
  final m = RegExp(r'^(-?[\d.]+)\s*(px|pt|cm|mm|em|rem|in|%)?').firstMatch(v);
  if (m == null) return null;
  final n = double.tryParse(m.group(1)!);
  if (n == null || n <= 0) return null;
  final em = switch (m.group(2)) {
    'pt' => n / 12,
    'cm' => n * 37.8 / 16,
    'mm' => n * 3.78 / 16,
    'in' => n * 96 / 16,
    'em' || 'rem' => n,
    '%' => n / 100 * 40,
    _ => n / 16,
  };
  return em.clamp(0, 12).toDouble();
}
