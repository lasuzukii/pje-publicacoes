import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/erros.dart';
import '../../core/estagiarios.dart';
import '../../data/models/perfil.dart';
import '../../shared/widgets/escolha_estagiario.dart';
import '../../shared/widgets/estados.dart';
import '../conta/conta_page.dart';
import '../sessao/sessao_controller.dart';

/// Criar (sem [existente]) ou editar um perfil de advogado.
class PerfilFormPage extends StatefulWidget {
  const PerfilFormPage({
    super.key,
    this.existente,
    this.primeiroAcesso = false,
  });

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
  late final _oab = TextEditingController(text: widget.existente?.oab);
  late final _email = TextEditingController(text: widget.existente?.email);
  late bool _receberEmail = widget.existente?.receberEmail ?? false;
  late final Tratamento _tratamento =
      widget.existente?.tratamento ??
      context.read<SessaoController>().perfilOuNulo?.tratamento ??
      Tratamento.doutor;
  late String _hora = widget.existente?.resumoHora ?? Perfil.horaPadrao;
  late Estagiario _estagiario =
      widget.existente?.estagiario ??
      context.read<SessaoController>().estagiarioParaNovoAdvogado();
  bool _salvando = false;
  String? _erro;

  bool get _editando => widget.existente != null;

  bool _buscandoNome = false;
  String _nomeAutomatico = '';
  String _oabBuscada = '';
  Timer? _espera;

  /// Resultado da última consulta da OAB no Diário (para [_oabBuscada]).
  OabEncontrada? _oabAchada;
  bool _oabNaoAchada = false;
  bool _oabSemConsulta = false;

  /// OAB original de quem está sendo editado: não precisa conferir de novo.
  late final String _oabOriginal = _chaveOab(widget.existente?.oab ?? '');

  String _chaveOab(String t) {
    final (numero, uf) = separarOab(t);
    return numero.isEmpty ? '' : '$numero/$uf';
  }

  /// Ao parar de digitar a OAB, procura o nome no Diário. Basta o número:
  /// se ele for de uma pessoa só, o app completa a UF também.
  void _oabMudou(String t) {
    _espera?.cancel();
    if (_chaveOab(t) != _oabBuscada) {
      setState(() {
        _oabAchada = null;
        _oabNaoAchada = false;
        _oabSemConsulta = false;
      });
    }
    _espera = Timer(const Duration(milliseconds: 700), () => _procurarOab());
  }

  Future<void> _procurarOab() async {
    final (numero, uf) = separarOab(_oab.text);
    final chave = '$numero/$uf';
    if (numero.length < 3 || chave == _oabBuscada) return;
    _oabBuscada = chave;
    setState(() => _buscandoNome = true);
    OabEncontrada? achada;
    var falhou = false;
    try {
      achada = await context.read<SessaoController>().repo.nomePelaOab(
        numero,
        uf,
      );
    } on ApiException {
      falhou = true;
    }
    if (!mounted || _chaveOab(_oab.text) != chave) {
      if (mounted) setState(() => _buscandoNome = false);
      return;
    }
    setState(() {
      _buscandoNome = false;
      _oabSemConsulta = falhou;
      if (falhou) _oabBuscada = '';
      _oabNaoAchada = !falhou && achada == null;
      _oabAchada = achada;
      if (achada == null) return;
      if (uf.isEmpty && achada.uf.isNotEmpty) {
        final texto = '$numero/${achada.uf}';
        _oab.value = TextEditingValue(
          text: texto,
          selection: TextSelection.collapsed(offset: texto.length),
        );
        _oabBuscada = '$numero/${achada.uf}';
      }
      final agora = _nome.text.trim();
      if (agora.isEmpty || agora == _nomeAutomatico) {
        _nome.text = achada.nome;
        _nomeAutomatico = achada.nome;
      }
    });
  }

  String get _ajudaOab {
    if (_buscandoNome) return 'Procurando essa OAB no Diário...';
    if (_oabAchada case final a?) return 'OAB encontrada no Diário: ${a.nome}.';
    if (_oabNaoAchada) {
      return 'Não achei essa OAB em publicações do último ano. Confira o número.';
    }
    if (_oabSemConsulta) {
      return 'Não consegui consultar o Diário agora. Confira a OAB e o nome.';
    }
    return 'Digite o número (ex.: 123456/SP). Preencho o nome como aparece no Diário.';
  }

  /// Antes de aceitar: a OAB precisa aparecer no Diário. Se não aparecer,
  /// pergunta se é isso mesmo (advogado novo pode ainda não ter publicação).
  Future<bool> _oabConferida() async {
    final chave = _chaveOab(_oab.text);
    if (chave.isEmpty || chave == _oabOriginal) return true;
    _espera?.cancel();
    if (chave != _oabBuscada || _buscandoNome) {
      await _procurarOab();
      if (!mounted) return false;
    }
    if (_oabAchada != null) return true;
    final cadastrar = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Confira a OAB'),
        content: Text(
          _oabSemConsulta
              ? 'Não consegui consultar o Diário agora para conferir a OAB '
                    '$chave. Quer cadastrar assim mesmo?'
              : 'Não achei a OAB $chave em nenhuma publicação do último ano. '
                    'Pode ser um número errado ou um advogado sem publicações. '
                    'Quer cadastrar assim mesmo?',
        ),
        actions: [
          TextButton(
            key: const Key('oab-corrigir'),
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Corrigir'),
          ),
          FilledButton(
            key: const Key('oab-cadastrar-assim'),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Cadastrar assim mesmo'),
          ),
        ],
      ),
    );
    return cadastrar ?? false;
  }

  Future<void> _escolherHora() async {
    final partes = _hora.split(':');
    final escolhida = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(
        hour: int.parse(partes[0]),
        minute: int.parse(partes[1]),
      ),
      helpText: 'Horário do e-mail diário',
      builder: (ctx, filho) => MediaQuery(
        data: MediaQuery.of(ctx).copyWith(alwaysUse24HourFormat: true),
        child: filho!,
      ),
    );
    if (escolhida == null || !mounted) return;
    setState(
      () => _hora =
          '${escolhida.hour.toString().padLeft(2, '0')}:${escolhida.minute.toString().padLeft(2, '0')}',
    );
  }

  @override
  void dispose() {
    _espera?.cancel();
    _nome.dispose();
    _oab.dispose();
    _email.dispose();
    super.dispose();
  }

  bool get _temEmail => _email.text.trim().isNotEmpty;

  /// Primeiro e-mail digitado no cadastro: já liga o resumo por e-mail.
  void _emailMudou(String t) {
    final tem = t.trim().isNotEmpty;
    setState(() {
      if (tem && !_editando && !_emailTocado) _receberEmail = true;
      if (tem) _emailTocado = true;
    });
  }

  bool _emailTocado = false;

  PerfilEntrada _entrada() {
    final (numero, uf) = separarOab(_oab.text);
    return PerfilEntrada(
      nome: _nome.text.trim(),
      oabNumero: numero,
      oabUf: uf,
      email: _email.text.trim(),
      receberEmail: _receberEmail && _temEmail,
      estagiario: _estagiario,
      resumoHora: _hora,
      tratamento: _tratamento,
    );
  }

  Future<void> _salvar() async {
    if (!_form.currentState!.validate()) return;
    if (!await _oabConferida() || !mounted) return;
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
        // entra no escritório aberto sozinho (o servidor põe)
        await sessao.criarPerfil(entrada);
      }
      if (!mounted) return;
      mostrarAviso(
        context,
        _editando
            ? 'Perfil atualizado, chefe.'
            : 'Pronto, chefe: agora também acompanho ${entrada.nome}.',
      );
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
        title: Text(_editando ? 'Editar advogado' : 'Monitorar advogado'),
        automaticallyImplyLeading: !widget.primeiroAcesso,
        actions: [
          if (widget.primeiroAcesso && context.read<SessaoController>().logado)
            TextButton(
              onPressed: _salvando
                  ? null
                  : context.read<SessaoController>().sair,
              child: const Text('Sair'),
            )
          else if (widget.primeiroAcesso)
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
              mensagem:
                  'Estou lendo o Diário dos últimos 30 dias, chefe...'
                  '\nIsso pode levar até um minuto.',
            )
          : LarguraLimitada(
              largura: 560,
              child: Form(
                key: _form,
                child: ListView(
                  padding: const EdgeInsets.all(20),
                  children: [
                    if (widget.primeiroAcesso &&
                        context.read<SessaoController>().logado) ...[
                      const ConvitesRecebidos(),
                      const SizedBox(height: 8),
                      _PerfisSemDono(ocupado: _salvando),
                    ],
                    if (widget.primeiroAcesso) ...[
                      Text(
                        'Muito prazer, chefe! Quem eu devo acompanhar?',
                        style: tema.textTheme.headlineSmall,
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'Guardo tudo que sair no Diário de Justiça com este nome '
                        'ou OAB e monto um resumo toda manhã.',
                        style: tema.textTheme.bodyMedium,
                      ),
                      const SizedBox(height: 20),
                    ],
                    TextFormField(
                      key: const Key('perfil-oab'),
                      controller: _oab,
                      onChanged: _oabMudou,
                      textCapitalization: TextCapitalization.characters,
                      decoration: InputDecoration(
                        labelText: 'OAB com a UF',
                        hintText: 'Ex.: 123456/SP',
                        helperText: _ajudaOab,
                        helperMaxLines: 3,
                        border: const OutlineInputBorder(),
                        suffixIcon: _buscandoNome
                            ? const Padding(
                                padding: EdgeInsets.all(12),
                                child: SizedBox.square(
                                  dimension: 18,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                ),
                              )
                            : null,
                      ),
                      validator: (v) {
                        final t = (v ?? '').trim();
                        if (t.isEmpty) return null;
                        final (numero, uf) = separarOab(t);
                        if (numero.isEmpty) return 'Use o formato 123456/SP.';
                        if (uf.isEmpty) return 'Escolha a UF. Ex.: $numero/SP';
                        return null;
                      },
                    ),
                    const SizedBox(height: 16),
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
                    TextFormField(
                      key: const Key('perfil-email'),
                      controller: _email,
                      onChanged: _emailMudou,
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
                            !RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$')
                                .hasMatch(t)) {
                          return 'E-mail inválido.';
                        }
                        return null;
                      },
                    ),
                    SwitchListTile(
                      key: const Key('perfil-receber-email'),
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Receber o resumo por e-mail'),
                      subtitle: _temEmail
                          ? null
                          : const Text('Preencha o e-mail para ligar.'),
                      value: _receberEmail && _temEmail,
                      onChanged: _temEmail
                          ? (v) => setState(() => _receberEmail = v)
                          : null,
                    ),
                    if (_receberEmail && _temEmail)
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
                          subtitle: const Text(
                            'Todo dia nesse horário mando tudo '
                            'o que saiu desde o último e-mail.',
                          ),
                          trailing: const Icon(Icons.edit_outlined),
                          onTap: _escolherHora,
                        ),
                      ),
                    const SizedBox(height: 16),
                    MontarEstagiario(
                      valor: _estagiario,
                      mostrarDesenho: false,
                      aoMudar: (e) => setState(() => _estagiario = e),
                    ),
                    if (_erro != null) ...[
                      const SizedBox(height: 8),
                      Text(
                        _erro!,
                        style: TextStyle(color: tema.colorScheme.error),
                      ),
                    ],
                    const SizedBox(height: 16),
                    FilledButton(
                      key: const Key('perfil-salvar'),
                      onPressed: _salvando ? null : _salvar,
                      child: Text(
                        _editando ? 'Salvar alterações' : 'Monitorar',
                      ),
                    ),
                  ],
                ),
              ),
            ),
    );
  }
}

/// Perfis do escritório que ainda não são de ninguém (por exemplo, criados
/// antes do login): a pessoa toca no dela em vez de cadastrar de novo.
class _PerfisSemDono extends StatefulWidget {
  const _PerfisSemDono({required this.ocupado});
  final bool ocupado;

  @override
  State<_PerfisSemDono> createState() => _PerfisSemDonoState();
}

class _PerfisSemDonoState extends State<_PerfisSemDono> {
  bool _ocupado = false;

  Future<void> _assumir(Perfil p) async {
    final sessao = context.read<SessaoController>();
    setState(() => _ocupado = true);
    try {
      await sessao.assumirPerfil(p);
    } on ApiException catch (e) {
      if (mounted) mostrarAviso(context, e.mensagem, erro: true);
    } finally {
      if (mounted) setState(() => _ocupado = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final livres = context.watch<SessaoController>().perfisSemDono;
    if (livres.isEmpty) return const SizedBox.shrink();
    final tema = Theme.of(context);
    return Card(
      key: const Key('perfis-sem-dono'),
      margin: const EdgeInsets.only(bottom: 16),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
              child: Text(
                'Algum destes perfis é o seu?',
                style: tema.textTheme.titleMedium,
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Text(
                'Cada pessoa fica sempre no próprio perfil. As publicações '
                'dos colegas aparecem na aba Buscar.',
                style: tema.textTheme.bodySmall,
              ),
            ),
            for (final p in livres)
              ListTile(
                leading: const Icon(Icons.badge_outlined),
                title: Text(p.nome),
                subtitle: p.oab.isEmpty ? null : Text('OAB ${p.oab}'),
                trailing: FilledButton.tonal(
                  key: ValueKey('assumir-perfil-${p.id}'),
                  onPressed: _ocupado || widget.ocupado
                      ? null
                      : () => _assumir(p),
                  child: const Text('Sou eu'),
                ),
              ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
              child: Text(
                'Se não for nenhum, cadastre sua OAB abaixo.',
                style: tema.textTheme.bodySmall,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
