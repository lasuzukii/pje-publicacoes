import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/constantes.dart';
import '../../core/erros.dart';
import '../../core/estagiarios.dart';
import '../../core/login.dart';
import '../sessao/sessao_controller.dart';
import 'conta_page.dart';
import '../../shared/widgets/logo_app.dart';
import '../../core/raios.dart';

/// Tela de entrada: Google ou e-mail e senha (tela do Cognito, em português).
/// Os dados ficam no servidor, ligados à conta: entrando de qualquer
/// aparelho, a pessoa encontra tudo.
class EntrarPage extends StatefulWidget {
  const EntrarPage({super.key});

  @override
  State<EntrarPage> createState() => _EntrarPageState();
}

class _EntrarPageState extends State<EntrarPage> {
  late final SessaoController _sessao = context.read<SessaoController>();
  ProvedorLogin? _entrando;
  late String? _erro = _sessao.erro?.mensagem;

  Future<void> _entrar(ProvedorLogin p) async {
    setState(() {
      _entrando = p;
      _erro = null;
    });
    try {
      await _sessao.entrar(p);
    } on LoginCancelado {
      // fechou a janela: fica na tela
    } on ApiException catch (e) {
      if (mounted) setState(() => _erro = e.mensagem);
    } finally {
      if (mounted) setState(() => _entrando = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final e = context.select<SessaoController, Estagiario>((s) => s.estagiario);
    final ocupado = _entrando != null;
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Card(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(24, 28, 24, 20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Center(child: RostoEstagiario(e, tamanho: 104)),
                      const SizedBox(height: 16),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          const LogoApp(tamanho: 36),
                          const SizedBox(width: 10),
                          Flexible(
                            child: Text(
                              Constantes.nomeApp,
                              textAlign: TextAlign.center,
                              style: tema.textTheme.headlineSmall,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'Bom ver você, chefe! Entre na sua conta e eu '
                        'mostro suas publicações em qualquer aparelho.',
                        key: const Key('entrar-fala'),
                        textAlign: TextAlign.center,
                        style: tema.textTheme.bodyLarge,
                      ),
                      const SizedBox(height: 24),
                      if (context
                          .watch<SessaoController>()
                          .outrasContas
                          .isNotEmpty) ...[
                        Text(
                          'Quem está usando?',
                          key: const Key('entrar-quem'),
                          style: tema.textTheme.titleMedium,
                        ),
                        const SizedBox(height: 4),
                        for (final c
                            in context.watch<SessaoController>().outrasContas)
                          ListTile(
                            key: ValueKey('entrar-conta-${c.id}'),
                            contentPadding: EdgeInsets.zero,
                            leading: AvatarConta(membro: c.eu),
                            title: Text(c.nome),
                            subtitle: Text(c.eu.email),
                            trailing: const Icon(Icons.chevron_right),
                            onTap: ocupado
                                ? null
                                : () => _sessao.trocarConta(c.id),
                          ),
                        const SizedBox(height: 8),
                        Text(
                          'Ou entre com outra conta:',
                          style: tema.textTheme.bodyMedium,
                        ),
                        const SizedBox(height: 12),
                      ],
                      _BotaoGoogle(
                        carregando: _entrando == ProvedorLogin.google,
                        aoTocar: ocupado
                            ? null
                            : () => _entrar(ProvedorLogin.google),
                      ),
                      const SizedBox(height: 12),
                      FilledButton.tonalIcon(
                        key: const Key('entrar-email'),
                        onPressed: ocupado
                            ? null
                            : () => _entrar(ProvedorLogin.email),
                        style: FilledButton.styleFrom(
                          minimumSize: const Size.fromHeight(48),
                        ),
                        icon: _entrando == ProvedorLogin.email
                            ? const SizedBox.square(
                                dimension: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : const Icon(Icons.mail_outline),
                        label: const Text('Entrar com e-mail e senha'),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'Primeira vez? Na tela que abrir, toque em '
                        '"Criar conta".',
                        textAlign: TextAlign.center,
                        style: tema.textTheme.bodySmall,
                      ),
                      if (_erro != null) ...[
                        const SizedBox(height: 16),
                        Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: tema.colorScheme.errorContainer,
                            borderRadius: Raios.bMedio,
                          ),
                          child: Text(
                            _erro!,
                            style: TextStyle(
                              color: tema.colorScheme.onErrorContainer,
                            ),
                          ),
                        ),
                      ],
                      const SizedBox(height: 20),
                      const Divider(),
                      Wrap(
                        alignment: WrapAlignment.center,
                        children: [
                          TextButton(
                            key: const Key('entrar-chave'),
                            onPressed: ocupado
                                ? null
                                : _sessao.usarChaveDeAcesso,
                            child: const Text('Usar chave de acesso'),
                          ),
                          TextButton(
                            key: const Key('entrar-demo'),
                            onPressed: ocupado ? null : _sessao.entrarModoDemo,
                            child: const Text('Conhecer o app'),
                          ),
                        ],
                      ),
                    ],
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

/// Botão no padrão do Google: fundo branco, borda cinza e o "G" colorido.
class _BotaoGoogle extends StatelessWidget {
  const _BotaoGoogle({required this.aoTocar, required this.carregando});
  final VoidCallback? aoTocar;
  final bool carregando;

  @override
  Widget build(BuildContext context) => OutlinedButton(
    key: const Key('entrar-google'),
    onPressed: aoTocar,
    style: OutlinedButton.styleFrom(
      minimumSize: const Size.fromHeight(48),
      backgroundColor: Colors.white,
      foregroundColor: const Color(0xFF1F1F1F),
      side: const BorderSide(color: Color(0xFF747775)),
      shape: RoundedRectangleBorder(borderRadius: Raios.bDialogo),
    ),
    child: Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        carregando
            ? const SizedBox.square(
                dimension: 18,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            : const SizedBox.square(
                dimension: 18,
                child: CustomPaint(painter: _LogoG()),
              ),
        const SizedBox(width: 12),
        const Flexible(
          child: Text('Entrar com Google', overflow: TextOverflow.ellipsis),
        ),
      ],
    ),
  );
}

class _LogoG extends CustomPainter {
  const _LogoG();

  @override
  void paint(Canvas canvas, Size size) {
    final r = size.width / 2;
    final c = Offset(r, r);
    final traco = size.width * 0.2;
    final ret = Rect.fromCircle(center: c, radius: r - traco / 2);
    Paint p(int cor) => Paint()
      ..color = Color(cor)
      ..style = PaintingStyle.stroke
      ..strokeWidth = traco;
    const g = 3.14159265 / 180;
    canvas.drawArc(ret, -40 * g, -95 * g, false, p(0xFFEA4335)); // vermelho
    canvas.drawArc(ret, -135 * g, -90 * g, false, p(0xFFFBBC05)); // amarelo
    canvas.drawArc(ret, -225 * g, -95 * g, false, p(0xFF34A853)); // verde
    canvas.drawArc(ret, -320 * g, -40 * g, false, p(0xFF4285F4)); // azul
    canvas.drawRect(
      Rect.fromLTWH(r, r - traco / 2, r - traco / 2 + traco / 2, traco),
      Paint()..color = const Color(0xFF4285F4),
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
