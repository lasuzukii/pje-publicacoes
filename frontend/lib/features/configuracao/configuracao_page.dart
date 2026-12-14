import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/constantes.dart';
import '../../core/erros.dart';
import '../../shared/widgets/estados.dart';
import '../sessao/sessao_controller.dart';

/// Endereço do servidor + chave de acesso, ou modo demonstração.
class ConfiguracaoPage extends StatefulWidget {
  const ConfiguracaoPage({super.key});

  @override
  State<ConfiguracaoPage> createState() => _ConfiguracaoPageState();
}

class _ConfiguracaoPageState extends State<ConfiguracaoPage> {
  late final SessaoController _sessao = context.read<SessaoController>();
  late final _servidor = TextEditingController(
    text: _sessao.servidor.isEmpty
        ? Constantes.servidorSugerido()
        : _sessao.servidor,
  );
  late final _chave = TextEditingController(
    text: _sessao.chave.isEmpty ? Constantes.chavePadrao : _sessao.chave,
  );
  bool _mostrarChave = false;
  late bool _avancado = _sessao.erro != null || _sessao.chave.isNotEmpty;
  bool _testando = false;
  late String? _erro = _sessao.erro?.mensagem;

  @override
  void dispose() {
    _servidor.dispose();
    _chave.dispose();
    super.dispose();
  }

  Future<void> _conectar() async {
    FocusScope.of(context).unfocus();
    setState(() {
      _testando = true;
      _erro = null;
    });
    try {
      await _sessao.conectar(_servidor.text, _chave.text);
      if (mounted) mostrarAviso(context, 'Conectado ao servidor.');
    } on ApiException catch (e) {
      if (mounted) {
        setState(() {
          _erro = e.mensagem;
          _avancado = true;
        });
      }
    } finally {
      if (mounted) setState(() => _testando = false);
    }
  }

  Future<void> _demo() async {
    setState(() => _testando = true);
    try {
      await _sessao.entrarModoDemo();
    } finally {
      if (mounted) setState(() => _testando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final sessao = context.watch<SessaoController>();
    return Scaffold(
      appBar: AppBar(
        title: const Text('Configuração'),
        leading: sessao.podeVoltarDaConfiguracao
            ? IconButton(
                tooltip: 'Voltar',
                icon: const Icon(Icons.arrow_back),
                onPressed: sessao.voltarDaConfiguracao,
              )
            : null,
        automaticallyImplyLeading: false,
      ),
      body: LarguraLimitada(
        largura: 560,
        child: AutofillGroup(
          child: ListView(
            padding: const EdgeInsets.all(20),
            children: [
              Icon(
                Icons.gavel_rounded,
                size: 48,
                color: tema.colorScheme.primary,
              ),
              const SizedBox(height: 8),
              Text(
                Constantes.nomeApp,
                textAlign: TextAlign.center,
                style: tema.textTheme.headlineSmall,
              ),
              const SizedBox(height: 4),
              Text(
                'Toque em Conectar para começar.',
                textAlign: TextAlign.center,
                style: tema.textTheme.bodyMedium,
              ),
              const SizedBox(height: 24),
              FilledButton.icon(
                key: const Key('config-conectar'),
                onPressed: _testando ? null : _conectar,
                icon: _testando
                    ? const SizedBox.square(
                        dimension: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.wifi_tethering),
                label: const Text('Conectar'),
              ),
              if (_erro != null) ...[
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: tema.colorScheme.errorContainer,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        Icons.error_outline,
                        color: tema.colorScheme.onErrorContainer,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          _erro!,
                          style: TextStyle(
                            color: tema.colorScheme.onErrorContainer,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 12),
              Align(
                child: TextButton.icon(
                  key: const Key('config-avancado'),
                  onPressed: () => setState(() => _avancado = !_avancado),
                  icon: Icon(_avancado ? Icons.expand_less : Icons.expand_more),
                  label: const Text('Avançado'),
                ),
              ),
              if (_avancado) ...[
                const SizedBox(height: 8),
                TextField(
                  key: const Key('config-servidor'),
                  controller: _servidor,
                  keyboardType: TextInputType.url,
                  autocorrect: false,
                  decoration: const InputDecoration(
                    labelText: 'Endereço do servidor',
                    helperText: 'Já vem preenchido com o servidor padrão',
                    border: OutlineInputBorder(),
                    prefixIcon: Icon(Icons.dns_outlined),
                  ),
                ),
                const SizedBox(height: 16),
                TextField(
                  key: const Key('config-chave'),
                  controller: _chave,
                  obscureText: !_mostrarChave,
                  autocorrect: false,
                  enableSuggestions: false,
                  autofillHints: const [AutofillHints.password],
                  onSubmitted: (_) => _conectar(),
                  decoration: InputDecoration(
                    labelText: 'Chave de acesso',
                    helperText: 'Fornecida por quem instalou o servidor',
                    border: const OutlineInputBorder(),
                    prefixIcon: const Icon(Icons.key_outlined),
                    suffixIcon: IconButton(
                      tooltip: _mostrarChave
                          ? 'Esconder chave'
                          : 'Mostrar chave',
                      icon: Icon(
                        _mostrarChave
                            ? Icons.visibility_off_outlined
                            : Icons.visibility_outlined,
                      ),
                      onPressed: () =>
                          setState(() => _mostrarChave = !_mostrarChave),
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 28),
              const Divider(),
              const SizedBox(height: 12),
              Text(
                'Só quer conhecer o app?',
                textAlign: TextAlign.center,
                style: tema.textTheme.titleSmall,
              ),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                key: const Key('config-demo'),
                onPressed: _testando ? null : _demo,
                icon: const Icon(Icons.play_circle_outline),
                label: const Text('Usar modo demonstração'),
              ),
              const SizedBox(height: 6),
              Text(
                'Usa dados fictícios, sem conectar ao servidor.',
                textAlign: TextAlign.center,
                style: tema.textTheme.bodySmall,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
