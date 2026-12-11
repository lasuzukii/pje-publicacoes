import 'package:cupertino_ui/cupertino_ui.dart'
    show GlobalCupertinoLocalizations;
import 'package:flutter_localizations/flutter_localizations.dart'
    show GlobalWidgetsLocalizations;
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'core/constantes.dart';
import 'core/erros.dart';
import 'core/estagiarios.dart';
import 'core/tema.dart';
import 'features/configuracao/configuracao_page.dart';
import 'features/conta/entrar_page.dart';
import 'features/exportar/exportador_pdf.dart';
import 'features/perfil/perfil_form_page.dart';
import 'features/sessao/sessao_controller.dart';
import 'features/shell/shell_page.dart';
import 'shared/widgets/estados.dart';

class PjeApp extends StatelessWidget {
  PjeApp({super.key, required this.sessao, ExportadorPdf? exportador})
    : exportador = exportador ?? ExportadorPdf();

  final SessaoController sessao;
  final ExportadorPdf exportador;

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider.value(value: sessao),
        Provider.value(value: exportador),
      ],
      child: Selector<SessaoController, (Estagiario, ThemeMode, double)>(
        selector: (_, s) => (s.estagiario, s.modoTema, s.tamanhoLetra),
        builder: (context, v, _) => MaterialApp(
          title: Constantes.nomeApp,
          debugShowCheckedModeBanner: false,
          theme: temaClaro(v.$1),
          darkTheme: temaEscuro(v.$1),
          themeMode: v.$2,
          // Tamanho da letra escolhido no Perfil, por cima do do sistema.
          builder: (context, filho) {
            final mq = MediaQuery.of(context);
            return MediaQuery(
              data: mq.copyWith(
                textScaler: TextScaler.linear(mq.textScaler.scale(1) * v.$3),
              ),
              child: filho!,
            );
          },
          locale: const Locale('pt', 'BR'),
          supportedLocales: const [Locale('pt', 'BR')],
          localizationsDelegates: const [
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          home: const _Entrada(),
        ),
      ),
    );
  }
}

/// Escolhe a tela conforme a etapa da sessão (fluxo F1).
class _Entrada extends StatelessWidget {
  const _Entrada();

  @override
  Widget build(BuildContext context) {
    final sessao = context.watch<SessaoController>();
    return switch (sessao.etapa) {
      EtapaSessao.iniciando => const Scaffold(
        body: Carregando(mensagem: 'Conectando ao servidor...'),
      ),
      EtapaSessao.entrar => const EntrarPage(),
      EtapaSessao.configuracao => const ConfiguracaoPage(),
      EtapaSessao.erroConexao => const _ErroConexao(),
      EtapaSessao.novoPerfil => const PerfilFormPage(primeiroAcesso: true),
      EtapaSessao.pronto => const ShellPage(),
    };
  }
}

class _ErroConexao extends StatelessWidget {
  const _ErroConexao();

  @override
  Widget build(BuildContext context) {
    final sessao = context.read<SessaoController>();
    return Scaffold(
      appBar: AppBar(title: const Text(Constantes.nomeApp)),
      body: EstadoVazio(
        icone: Icons.cloud_off_outlined,
        titulo: 'Não foi possível conectar',
        texto: sessao.erro == null
            ? MensagensErro.semConexao
            : mensagemDeErro(sessao.erro!),
        acao: Wrap(
          spacing: 12,
          runSpacing: 8,
          alignment: WrapAlignment.center,
          children: [
            FilledButton.icon(
              onPressed: sessao.iniciar,
              icon: const Icon(Icons.refresh),
              label: const Text('Tentar de novo'),
            ),
            OutlinedButton.icon(
              onPressed: sessao.abrirConfiguracao,
              icon: const Icon(Icons.settings_outlined),
              label: const Text('Configuração'),
            ),
          ],
        ),
      ),
    );
  }
}
