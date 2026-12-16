import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pje_publicacoes/app.dart';
import 'package:pje_publicacoes/core/config_store.dart';
import 'package:pje_publicacoes/core/tema.dart';
import 'package:pje_publicacoes/data/repositories/fake_pje_repository.dart';
import 'package:pje_publicacoes/features/sessao/sessao_controller.dart';
import 'package:pje_publicacoes/shared/widgets/abertura_animada.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../helpers.dart';

Future<SessaoController> _sessao(Map<String, Object> prefs) async {
  SharedPreferences.setMockInitialValues(prefs);
  return SessaoController(
    config: ConfigStore(await SharedPreferences.getInstance()),
    criarRepositorio: (_, _) => FakePjeRepository(),
    criarDemo: FakePjeRepository.new,
  );
}

bool _temFundo(WidgetTester t, Color cor) => t
    .widgetList<ColoredBox>(
      find.descendant(
        of: find.byType(AberturaAnimada),
        matching: find.byType(ColoredBox),
      ),
    )
    .any((b) => b.color == cor);

void main() {
  test('cor em hex vai e volta', () {
    expect(hexDeCor(const Color(0xFF191113)), '#191113');
    expect(corDeHex('#191113'), const Color(0xFF191113));
    expect(corDeHex('azul'), isNull);
    expect(corDeHex(null), isNull);
  });

  testWidgets('o arquivo da abertura abre no claro e no escuro', (t) async {
    TestWidgetsFlutterBinding.ensureInitialized();
    for (final escuro in [false, true]) {
      final c = await t.runAsync(() => carregarAbertura(escuro: escuro));
      expect(c!.duration.inMilliseconds, closeTo(4600, 20));
      expect(c.warnings, isEmpty);
    }
  });

  testWidgets('abertura usa o fundo salvo do tema escuro e pula ao tocar', (
    t,
  ) async {
    definirTamanho(t, celular);
    final sessao = await _sessao({
      'tema': 'escuro',
      'abertura_fundo_escuro': '#191113',
    });
    await t.pumpWidget(PjeApp(sessao: sessao, abertura: true));
    expect(find.byType(AberturaAnimada), findsOneWidget);
    expect(_temFundo(t, const Color(0xFF191113)), isTrue);

    await t.tap(find.byType(AberturaAnimada));
    await t.pump();
    await t.pump(const Duration(milliseconds: 300));
    await t.pump();
    expect(find.byType(AberturaAnimada), findsNothing);
  });

  testWidgets('sem nada salvo, segue o tema do sistema', (t) async {
    definirTamanho(t, celular);
    t.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
    addTearDown(t.platformDispatcher.clearPlatformBrightnessTestValue);
    final sessao = await _sessao({});
    await t.pumpWidget(PjeApp(sessao: sessao, abertura: true));
    expect(_temFundo(t, temaEscuro().scaffoldBackgroundColor), isTrue);
    await t.tap(find.byType(AberturaAnimada));
    await t.pump(const Duration(milliseconds: 300));
    await t.pump();
  });

  testWidgets('ao abrir o perfil, guarda o fundo do tema para a abertura', (
    t,
  ) async {
    final sessao = await montarApp(t);
    final prefs = await SharedPreferences.getInstance();
    final e = sessao.estagiario;
    expect(
      prefs.getString('abertura_fundo_claro'),
      hexDeCor(temaClaro(e).scaffoldBackgroundColor),
    );
    expect(
      prefs.getString('abertura_fundo_escuro'),
      hexDeCor(temaEscuro(e).scaffoldBackgroundColor),
    );
  });
}
