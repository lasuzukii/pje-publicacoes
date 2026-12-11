import 'package:flutter/foundation.dart';

abstract final class Constantes {
  static const nomeApp = 'Digníssimo Estagiário';

  /// De onde vêm os dados.
  static const fonteDados = 'Comunica PJe / DJEN';
  static const versaoApp = '1.3.0';

  /// Servidor padrão (EC2 em São Paulo). Pode ser trocado na compilação com
  /// `--dart-define=PJE_SERVIDOR=...` ou na tela de Configuração.
  static const servidorPadrao = String.fromEnvironment(
    'PJE_SERVIDOR',
    defaultValue: 'http://52.67.160.198',
  );

  /// Servidor sugerido na Configuração. Na versão web publicada no próprio
  /// servidor, usa o mesmo endereço da página.
  static String servidorSugerido() {
    if (kIsWeb && const String.fromEnvironment('PJE_SERVIDOR').isEmpty) {
      final base = Uri.base;
      final local = base.host == 'localhost' || base.host == '127.0.0.1';
      if (base.scheme.startsWith('http') && !local) return base.origin;
    }
    return servidorPadrao;
  }

  /// Chave de acesso pré-preenchida (opcional, `--dart-define=PJE_CHAVE=...`).
  static const chavePadrao = String.fromEnvironment('PJE_CHAVE');

  /// Abaixo desta largura: barra inferior; a partir dela: menu lateral.
  static const larguraMenuLateral = 700.0;

  /// Largura máxima do conteúdo, para leitura confortável em telas grandes.
  static const larguraMaximaConteudo = 960.0;

  static const ufs = [
    'AC', 'AL', 'AM', 'AP', 'BA', 'CE', 'DF', 'ES', 'GO', 'MA', 'MG', 'MS', //
    'MT', 'PA', 'PB', 'PE', 'PI', 'PR', 'RJ', 'RN', 'RO', 'RR', 'RS', 'SC',
    'SE', 'SP', 'TO',
  ];

  static const tribunais = [
    'STF', 'STJ', 'TST', 'TSE', //
    'TRF1', 'TRF2', 'TRF3', 'TRF4', 'TRF5', 'TRF6',
    'TJAC', 'TJAL', 'TJAM', 'TJAP', 'TJBA', 'TJCE', 'TJDFT', 'TJES', 'TJGO',
    'TJMA', 'TJMG', 'TJMS', 'TJMT', 'TJPA', 'TJPB', 'TJPE', 'TJPI', 'TJPR',
    'TJRJ', 'TJRN', 'TJRO', 'TJRR', 'TJRS', 'TJSC', 'TJSE', 'TJSP', 'TJTO',
    'TRT1', 'TRT2', 'TRT3', 'TRT4', 'TRT5', 'TRT6', 'TRT7', 'TRT8', 'TRT9',
    'TRT10', 'TRT11', 'TRT12', 'TRT13', 'TRT14', 'TRT15', 'TRT16', 'TRT17',
    'TRT18', 'TRT19', 'TRT20', 'TRT21', 'TRT22', 'TRT23', 'TRT24',
  ];
}
