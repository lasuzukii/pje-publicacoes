import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/constantes.dart';
import '../../core/erros.dart';
import '../../core/estagiarios.dart';
import '../../data/models/perfil.dart';
import '../../shared/widgets/escolha_estagiario.dart';
import '../../shared/widgets/estados.dart';
import '../sessao/sessao_controller.dart';

/// Criar (sem [existente]) ou editar um perfil de advogado.
class PerfilFormPage extends StatefulWidget {
  const PerfilFormPage({super.key, this.existente, this.primeiroAcesso = false});

  final Perfil? existente;

  /// Tela de entrada (sem perfil ainda): mostra boas-vindas e atalho para a
  /// Configuração em vez do botão voltar.
  final bool primeiroAcesso;

  @override
  State<PerfilFormPage> createState() => _PerfilFormPageState();
}

class _PerfilFormPageState extends State<PerfilFormPage> {
  final _form = GlobalKey<FormState>();
  late final _nome = TextEditingController(text: widget.existente?.nome);
  late final _oab = TextEditingController(text: widget.existente?.oabNumero);
  late final _email = TextEditingController(text: widget.existente?.email);
  late String _uf = widget.existente?.oabUf ?? '';
  late bool _receberEmail = widget.existente?.receberEmail ?? true;
  late String _hora = widget.existente?.resumoHora ?? Perfil.horaPadrao;
  late Estagiario _estagiario =
      widget.existente?.estagiario ?? Estagiario.padrao;
  bool _salvando = false;
  String? _erro;

  bool get _editando => widget.existente != null;

  Future<void> _escolherHora() async {
    final partes = _hora.split(':');
    final escolhida = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: int.parse(partes[0]), minute: int.parse(partes[1])),
      helpText: 'Horário do e-mail diário',
      builder: (ctx, filho) => MediaQuery(
        data: MediaQuery.of(ctx).copyWith(alwaysUse24HourFormat: true),
        child: filho!,
      ),
    );
    if (escolhida == null || !mounted) return;
    setState(() => _hora =
        '${escolhida.hour.toString().padLeft(2, '0')}:${escolhida.minute.toString().padLeft(2, '0')}');
  }

  @override
  void dispose() {
    _nome.dispose();
    _oab.dispose();
    _email.dispose();
    super.dispose();
  }

  PerfilEntrada _entrada() => PerfilEntrada(
        nome: _nome.text.trim(),
        oabNumero: _oab.text.trim(),
        oabUf: _oab.text.trim().isEmpty ? '' : _uf,
        email: _email.text.trim(),
        receberEmail: _receberEmail,
        estagiario: _estagiario,
        resumoHora: _hora,
      );

  Future<void> _salvar() async {
    if (!_form.currentState!.validate()) return;
    final entrada = _entrada();
    final erro = entrada.validar();
    if (erro != null) {
      setState(() => _erro = erro);
      return;
    }
    final sessao = context.read<SessaoController>();
    final nav = Navigator.of(context);
    setState(() {
      _salvando = true;
      _erro = null;
    });
    try {
      if (_editando) {
        await sessao.atualizarPerfil(entrada);
      } else {
        await sessao.criarPerfil(entrada);
      }
      if (!mounted) return;
      mostrarAviso(
          context,
          _editando
              ? 'Perfil atualizado, chefe.'
              : '${_estagiario.nome} ${_estagiario.feminino ? 'contratada' : 'contratado'} e já trabalhando, chefe.');
      if (nav.canPop()) nav.pop();
    } on ApiException catch (e) {
      if (mounted) setState(() => _erro = e.mensagem);
    } finally {
      if (mounted) setState(() => _salvando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        title: Text(_editando ? 'Editar perfil' : 'Novo perfil'),
        automaticallyImplyLeading: !widget.primeiroAcesso,
        actions: [
          if (widget.primeiroAcesso)
            TextButton(
              onPressed: _salvando
                  ? null
                  : context.read<SessaoController>().abrirConfiguracao,
              child: const Text('Configuração'),
            ),
        ],
      ),
      body: _salvando && !_editando
          ? const Carregando(
              mensagem: 'Estou lendo o Diário dos últimos 30 dias, doutor...'
                  '\nIsso pode levar até um minuto.')
          : LarguraLimitada(
              largura: 560,
              child: Form(
                key: _form,
                child: ListView(padding: const EdgeInsets.all(20), children: [
                  if (widget.primeiroAcesso) ...[
                    Text('Muito prazer, chefe! Quem eu devo acompanhar?',
                        style: tema.textTheme.headlineSmall),
                    const SizedBox(height: 6),
                    Text(
                      'Guardo tudo que sair no Diário de Justiça com este nome '
                      'ou OAB e monto um resumo toda manhã.',
                      style: tema.textTheme.bodyMedium,
                    ),
                    const SizedBox(height: 20),
                  ],
                  TextFormField(
                    key: const Key('perfil-nome'),
                    controller: _nome,
                    textCapitalization: TextCapitalization.words,
                    autofillHints: const [AutofillHints.name],
                    decoration: const InputDecoration(
                      labelText: 'Nome completo do advogado *',
                      helperText: 'Como aparece nas publicações',
                      border: OutlineInputBorder(),
                    ),
                    validator: (v) => (v ?? '').trim().length < 3
                        ? 'Informe o nome (pelo menos 3 letras).'
                        : null,
                  ),
                  const SizedBox(height: 16),
                  Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Expanded(
                      flex: 3,
                      child: TextFormField(
                        key: const Key('perfil-oab'),
                        controller: _oab,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                          labelText: 'Nº da OAB',
                          helperText: 'Opcional',
                          border: OutlineInputBorder(),
                        ),
                        validator: (v) {
                          final t = (v ?? '').trim();
                          if (t.isNotEmpty && !RegExp(r'^\d+$').hasMatch(t)) {
                            return 'Só números.';
                          }
                          return null;
                        },
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      flex: 2,
                      child: DropdownButtonFormField<String>(
                        key: const Key('perfil-uf'),
                        initialValue: _uf.isEmpty ? null : _uf,
                        isExpanded: true,
                        decoration: const InputDecoration(
                            labelText: 'UF', border: OutlineInputBorder()),
                        items: [
                          for (final uf in Constantes.ufs)
                            DropdownMenuItem(value: uf, child: Text(uf)),
                        ],
                        onChanged: (v) => setState(() => _uf = v ?? ''),
                        validator: (v) =>
                            _oab.text.trim().isNotEmpty && (v ?? '').isEmpty
                                ? 'Escolha a UF.'
                                : null,
                      ),
                    ),
                  ]),
                  const SizedBox(height: 16),
                  TextFormField(
                    key: const Key('perfil-email'),
                    controller: _email,
                    keyboardType: TextInputType.emailAddress,
                    autofillHints: const [AutofillHints.email],
                    decoration: const InputDecoration(
                      labelText: 'E-mail',
                      helperText: 'Opcional, para receber o resumo da manhã',
                      border: OutlineInputBorder(),
                    ),
                    validator: (v) {
                      final t = (v ?? '').trim();
                      if (t.isNotEmpty &&
                          !RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(t)) {
                        return 'E-mail inválido.';
                      }
                      return null;
                    },
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Receber o resumo por e-mail'),
                    value: _receberEmail,
                    onChanged: (v) => setState(() => _receberEmail = v),
                  ),
                  if (_receberEmail)
                    Card(
                      key: const Key('perfil-hora-card'),
                      elevation: 0,
                      margin: const EdgeInsets.only(top: 4),
                      color: tema.colorScheme.surfaceContainerHighest,
                      clipBehavior: Clip.antiAlias,
                      child: ListTile(
                        key: const Key('perfil-hora'),
                        leading: const Icon(Icons.schedule),
                        title: Text('Horário do e-mail: $_hora'),
                        subtitle: const Text('Todo dia nesse horário mando tudo '
                            'o que saiu desde o último e-mail.'),
                        trailing: const Icon(Icons.edit_outlined),
                        onTap: _escolherHora,
                      ),
                    ),
                  const SizedBox(height: 16),
                  Text('Seu estagiário', style: tema.textTheme.titleLarge),
                  const SizedBox(height: 4),
                  Text('Escolha o nome, o desenho e a cor de quem vai '
                      'trabalhar para você. Dá para mudar depois no Perfil.',
                      style: tema.textTheme.bodySmall),
                  const SizedBox(height: 12),
                  MontarEstagiario(
                    valor: _estagiario,
                    aoMudar: (e) => setState(() => _estagiario = e),
                  ),
                  if (_erro != null) ...[
                    const SizedBox(height: 8),
                    Text(_erro!, style: TextStyle(color: tema.colorScheme.error)),
                  ],
                  const SizedBox(height: 16),
                  FilledButton(
                    key: const Key('perfil-salvar'),
                    onPressed: _salvando ? null : _salvar,
                    child: Text(_editando ? 'Salvar alterações' : 'Criar perfil'),
                  ),
                ]),
              ),
            ),
    );
  }
}
