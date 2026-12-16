import 'dart:async';
import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:lottie/lottie.dart';
import 'package:material_ui/material_ui.dart';

/// Animação de abertura (Lottie de fundo transparente) por cima do app,
/// no [fundo] do tema escolhido. Toca uma vez e some; tocar, clicar, Esc ou
/// Enter pulam. Com "reduzir animações" ligado no aparelho, não se move:
/// mostra só o desenho final por um instante e some.
class AberturaAnimada extends StatefulWidget {
  const AberturaAnimada({
    super.key,
    required this.fundo,
    required this.escuro,
    required this.aoTerminar,
  });

  static const arquivo = 'assets/abertura/abertura.json';

  final Color fundo;
  final bool escuro;
  final VoidCallback aoTerminar;

  @override
  State<AberturaAnimada> createState() => _AberturaAnimadaState();
}

class _AberturaAnimadaState extends State<AberturaAnimada>
    with SingleTickerProviderStateMixin {
  late final AnimationController _anim = AnimationController(vsync: this);
  Timer? _limite;
  late final Future<LottieComposition> _composicao = carregarAbertura(
    escuro: widget.escuro,
  );
  bool _sumindo = false;
  bool _fim = false;
  bool _reduzido = false;

  @override
  void initState() {
    super.initState();
    // Se o arquivo demorar a carregar, não segura o app.
    _limite = Timer(const Duration(seconds: 3), () {
      if (_anim.duration == null) _pular();
    });
    _composicao.then(_carregou, onError: (_) => _pular());
    // Tecla global (sem foco próprio, para não disputar o foco inicial).
    HardwareKeyboard.instance.addHandler(_tecla);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _reduzido = MediaQuery.disableAnimationsOf(context);
  }

  void _carregou(LottieComposition c) {
    if (_sumindo || !mounted) return;
    _anim.duration = c.duration;
    if (_reduzido) {
      // Sem movimento: só o quadro final, parado, por um instante.
      _anim.value = 1;
      _limite?.cancel();
      _limite = Timer(const Duration(milliseconds: 1500), _pular);
      return;
    }
    _anim.forward().whenCompleteOrCancel(_pular);
  }

  /// Some com um esmaecer curto (o app já está pronto por baixo).
  void _pular() {
    if (_sumindo || !mounted) return;
    _limite?.cancel();
    setState(() => _sumindo = true);
  }

  void _terminar() {
    if (_fim) return;
    _fim = true;
    _limite?.cancel();
    scheduleMicrotask(widget.aoTerminar);
  }

  bool _tecla(KeyEvent e) {
    if (_sumindo ||
        e is! KeyDownEvent ||
        !_teclasPular.contains(e.logicalKey)) {
      return false;
    }
    _pular();
    return true;
  }

  @override
  void dispose() {
    _limite?.cancel();
    HardwareKeyboard.instance.removeHandler(_tecla);
    _anim.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final largura = MediaQuery.sizeOf(context).width;
    return Semantics(
      label: 'Abertura do Digníssimo Estagiário. Toque para pular.',
      button: true,
      onTap: _pular,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: _pular,
        child: AnimatedOpacity(
          opacity: _sumindo ? 0 : 1,
          duration: const Duration(milliseconds: 250),
          onEnd: () {
            if (_sumindo) _terminar();
          },
          child: ColoredBox(
            color: widget.fundo,
            child: Center(
              child: SizedBox(
                width: (largura * 0.8).clamp(240.0, 560.0),
                child: AspectRatio(
                  aspectRatio: 3 / 2,
                  child: FutureBuilder(
                    future: _composicao,
                    builder: (_, s) {
                      final c = s.data;
                      if (c == null) return const SizedBox.shrink();
                      return Lottie(composition: c, controller: _anim);
                    },
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

final _teclasPular = {
  LogicalKeyboardKey.escape,
  LogicalKeyboardKey.enter,
  LogicalKeyboardKey.space,
};

/// Lê o arquivo; no tema escuro, as letras e traços quase pretos do desenho
/// viram claros e as cores ficam mais vivas, para ler bem no fundo escuro.
/// (Troca no JSON porque os traços não têm nome para `ValueDelegate`.)
Future<LottieComposition> carregarAbertura({
  required bool escuro,
  AssetBundle? bundle,
}) async {
  final texto = await (bundle ?? rootBundle).loadString(
    AberturaAnimada.arquivo,
  );
  if (!escuro) return LottieComposition.fromBytes(utf8.encode(texto));
  final dados = jsonDecode(texto);
  _recolorir(dados);
  return LottieComposition.fromBytes(utf8.encode(jsonEncode(dados)));
}

void _recolorir(Object? o) {
  if (o is List) {
    for (final x in o) {
      _recolorir(x);
    }
    return;
  }
  if (o is! Map) return;
  if ((o['ty'] == 'fl' || o['ty'] == 'st') && o['c'] is Map) {
    final c = o['c'] as Map;
    final k = c['k'];
    if (c['a'] == 1 && k is List) {
      for (final q in k) {
        if (q is Map && q['s'] is List) q['s'] = _clarear(q['s'] as List);
      }
    } else if (k is List) {
      c['k'] = _clarear(k);
    }
  }
  for (final v in o.values) {
    _recolorir(v);
  }
}

/// [r, g, b, a] de 0 a 1, como no Lottie.
List<num> _clarear(List<dynamic> rgba) {
  if (rgba.length < 3 || rgba.any((v) => v is! num)) return rgba.cast<num>();
  final v = rgba.cast<num>();
  final cor = Color.from(
    alpha: 1,
    red: v[0].toDouble(),
    green: v[1].toDouble(),
    blue: v[2].toDouble(),
  );
  final hsl = HSLColor.fromColor(cor);
  final nova = hsl.saturation < 0.25
      ? const Color(0xFFE6E1DA)
      : hsl.withLightness((hsl.lightness + 0.28).clamp(0.0, 0.7)).toColor();
  return [nova.r, nova.g, nova.b, if (v.length > 3) v[3]];
}
