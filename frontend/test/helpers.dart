import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pje_publicacoes/app.dart';
import 'package:pje_publicacoes/core/armazenamento_local.dart';
import 'package:pje_publicacoes/core/config_store.dart';
import 'package:pje_publicacoes/core/erros.dart';
import 'package:pje_publicacoes/core/formatos.dart';
import 'package:pje_publicacoes/data/models/filtros.dart';
import 'package:pje_publicacoes/data/models/publicacao.dart';
import 'package:pje_publicacoes/shared/widgets/publicacao_card.dart';
import 'package:pje_publicacoes/data/repositories/fake_pje_repository.dart';
import 'package:pje_publicacoes/features/exportar/exportador_pdf.dart';
import 'package:pje_publicacoes/features/exportar/rasterizar_pdf.dart';
import 'package:pje_publicacoes/features/sessao/sessao_controller.dart';
import 'package:pje_publicacoes/features/shell/shell_page.dart';
import 'package:shared_preferences/shared_preferences.dart';

const celular = Size(390, 844);
const celularPequeno = Size(320, 568);
const tablet = Size(820, 1180);
const computador = Size(1366, 768);

const erroChave = ApiException(
  CodigosErro.chaveInvalida,
  MensagensErro.chaveInvalida,
  status: 401,
);
const erroRede = ApiException(CodigosErro.semConexao, MensagensErro.semConexao);
const erroLimite = ApiException(
  CodigosErro.pjeLimite,
  MensagensErro.pjeLimite,
  status: 503,
);

Future<void> prepararFormatos() {
  semRasterizador();
  return iniciarFormatos();
}

/// O `printing` não roda nos testes: sem original desenhado (o PDF usa o
/// texto). Testes que querem páginas trocam `rasterizarPdf`.
void semRasterizador() {
  if (identical(rasterizarPdf, rasterizadorPadrao)) {
    rasterizarPdf = (_) => const Stream.empty();
  }
}

void definirTamanho(WidgetTester tester, Size tamanho) {
  tester.view.physicalSize = tamanho;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

/// A demonstração não salva nada sozinha nem cria pastas. Nos testes que
/// precisam, isto cria as pastas "Audiência" e "Citação" e guarda as de audiência na pasta "Audiência", algumas em "Citação" e
/// outras sem pasta.
Future<void> salvarExemplos(FakePjeRepository repo, {int perfilId = 1}) async {
  final audiencia = await repo.criarPasta(perfilId, 'Audiência');
  final citacao = await repo.criarPasta(perfilId, 'Citação');
  final todas = (await repo.listarPublicacoes(
    perfilId,
    const FiltroPublicacoes(),
    itensPorPagina: 100,
  )).itens;
  var n = 0;
  for (final p in todas) {
    if (p.texto.contains('audiência')) {
      await repo.definirPastas(perfilId, p.id, [audiencia.id]);
    } else if (n++ % 5 == 0) {
      if (n % 2 == 0) {
        await repo.definirPastas(perfilId, p.id, [citacao.id]);
      } else {
        await repo.atualizarPublicacao(perfilId, p.id, favorita: true);
      }
    }
  }
}

/// Monta o app com um [FakePjeRepository] e já passa pela entrada.
/// [conectado]: simula servidor e chave já salvos no aparelho.
Future<SessaoController> montarApp(
  WidgetTester tester, {
  FakePjeRepository? repo,
  bool conectado = true,
  Size tamanho = celular,
  double escalaTexto = 1,
  bool esperar = true,
  ArmazenamentoLocal? armazenamento,
  List<(String, int)>? pdfsGerados,
  List<(String, List<int>)>? arquivosGerados,
  bool lerDiarioSozinho = false,
}) async {
  semRasterizador();
  definirTamanho(tester, tamanho);
  SharedPreferences.setMockInitialValues(
    conectado
        ? {'servidor': 'http://servidor-teste', 'chave': 'chave-teste'}
        : {},
  );
  final prefs = await SharedPreferences.getInstance();
  final r = repo ?? FakePjeRepository();
  final sessao = SessaoController(
    config: ConfigStore(prefs),
    criarRepositorio: (_, _) => r,
    criarDemo: FakePjeRepository.new,
    armazenamento: armazenamento,
    lerDiarioSozinho: lerDiarioSozinho,
  );
  await tester.pumpWidget(
    MediaQuery(
      data: MediaQueryData(
        size: tamanho,
        textScaler: TextScaler.linear(escalaTexto),
      ),
      child: PjeApp(
        sessao: sessao,
        exportador: ExportadorPdf(
          podeCompartilhar: true,
          salvar: (bytes, nome) async {
            pdfsGerados?.add((nome, bytes.length));
            return nome;
          },
          salvarArquivo: (bytes, nome, tipo) async {
            arquivosGerados?.add((nome, bytes));
            return nome;
          },
        ),
      ),
    ),
  );
  if (!esperar) {
    sessao.iniciar();
    await tester.pump();
    return sessao;
  }
  await sessao.iniciar();
  await tester.pumpAndSettle();
  return sessao;
}

/// Encontra um rótulo dentro da barra/menu de navegação.
Finder naNavegacao(String rotulo) => find.descendant(
  of: find.byWidgetPredicate((w) => w is NavigationBar || w is MenuLateral),
  matching: find.byWidgetPredicate((w) => w is Text && w.data == rotulo),
);

/// Arrasta a lista da tela visível para baixo (puxar para atualizar).
Future<void> puxarParaAtualizar(WidgetTester tester) async {
  await tester.fling(
    find
        .descendant(
          of: find.byType(RefreshIndicator),
          matching: find.byType(Scrollable),
        )
        .first,
    const Offset(0, 400),
    1000,
  );
  await tester.pumpAndSettle();
}

/// Publicações mostradas nos cartões da tela (o cartão não mostra o texto).
List<Publicacao> cartoes(WidgetTester tester) => [
  for (final c in tester.widgetList<PublicacaoCard>(
    find.byType(PublicacaoCard),
  ))
    c.publicacao,
];

/// Abre a janela Filtrar, deixa [mexer] escolher e aplica.
Future<void> filtrar(WidgetTester tester, Future<void> Function() mexer) async {
  await tester.tap(find.byKey(const Key('botao-filtrar')).first);
  await tester.pumpAndSettle();
  await mexer();
  await tester.tap(find.byKey(const Key('filtro-aplicar')));
  await tester.pumpAndSettle();
}

Future<void> irPara(WidgetTester tester, String aba) async {
  await tester.tap(naNavegacao(aba));
  await tester.pumpAndSettle();
}

Future<void> escolherNoDropdown(
  WidgetTester tester,
  Key campo,
  String valor,
) async {
  await tester.ensureVisible(find.byKey(campo));
  await tester.tap(find.byKey(campo));
  await tester.pumpAndSettle();
  await tester.scrollUntilVisible(
    find.text(valor).hitTestable(),
    48,
    scrollable: find.byType(Scrollable).last,
  );
  await tester.tap(find.text(valor).hitTestable().last);
  await tester.pumpAndSettle();
}

/// Rola até o elemento ficar no meio da tela e toca nele.
Future<void> tocarVisivel(
  WidgetTester tester,
  Finder alvo, {
  Type? pagina,
}) async {
  if (alvo.evaluate().isEmpty && pagina != null) {
    await tester.scrollUntilVisible(
      alvo,
      120,
      scrollable: find
          .descendant(
            of: find.byType(pagina),
            matching: find.byType(Scrollable),
          )
          .first,
    );
  }
  await Scrollable.ensureVisible(tester.element(alvo), alignment: 0.5);
  await tester.pumpAndSettle();
  await tester.tap(alvo);
  await tester.pumpAndSettle();
}

/// Abre uma das abas do Perfil (Conta, Monitorar advogados, Personalização).
Future<void> abrirAbaDoPerfil(WidgetTester tester, String chave) async {
  await tester.ensureVisible(find.byKey(Key(chave)));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(Key(chave)));
  await tester.pumpAndSettle();
}

/// Rola o formulário de perfil até o botão e toca nele.
Future<void> tocarNoFormulario(WidgetTester tester, Finder alvo) async {
  await tester.scrollUntilVisible(
    alvo,
    200,
    scrollable: find
        .descendant(of: find.byType(Form), matching: find.byType(Scrollable))
        .first,
  );
  await Scrollable.ensureVisible(tester.element(alvo), alignment: 0.5);
  await tester.pumpAndSettle();
  await tester.tap(alvo);
  await tester.pumpAndSettle();
}
