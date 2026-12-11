import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../features/sessao/sessao_controller.dart';

/// Chama [recarregar] na primeira exibição e sempre que
/// [SessaoController.versaoDados] mudar (sincronização, troca de perfil...).
mixin RecarregarAoMudarDados<T extends StatefulWidget> on State<T> {
  int? _versao;

  void recarregar();

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final v = context.watch<SessaoController>().versaoDados;
    if (v != _versao) {
      _versao = v;
      scheduleMicrotask(() {
        if (mounted) recarregar();
      });
    }
  }
}
