/// Erro padronizado do app. Toda falha de rede ou do servidor vira um
/// [ApiException] com um [codigo] do contrato (docs/API.md) e uma
/// [mensagem] pronta para mostrar ao usuário.
class ApiException implements Exception {
  const ApiException(this.codigo, this.mensagem, {this.status});

  final String codigo;
  final String mensagem;
  final int? status;

  bool get chaveInvalida => codigo == CodigosErro.chaveInvalida;

  /// Login vencido ou cancelado no servidor: volta para a tela de entrada.
  bool get sessaoExpirada =>
      codigo == CodigosErro.sessaoExpirada ||
      codigo == CodigosErro.loginNecessario;
  bool get semConexao => codigo == CodigosErro.semConexao;

  /// Falha de rede (servidor inalcançável ou lento): o app passa a usar os
  /// dados guardados no aparelho.
  bool get faltaDeConexao =>
      codigo == CodigosErro.semConexao ||
      codigo == CodigosErro.tempoEsgotado ||
      codigo == CodigosErro.semInternet;

  /// Sem conexão e sem dados guardados para responder.
  static const precisaInternet = ApiException(
    CodigosErro.semInternet,
    MensagensErro.precisaInternet,
  );

  /// Servidor fora do alcance.
  static const servidorForaDoAr = ApiException(
    CodigosErro.semConexao,
    MensagensErro.semConexao,
  );

  @override
  String toString() => 'ApiException($codigo, $mensagem)';
}

abstract final class CodigosErro {
  static const chaveInvalida = 'chave_invalida';
  static const sessaoExpirada = 'sessao_expirada';
  static const loginNecessario = 'login_necessario';
  static const naoEncontrado = 'nao_encontrado';
  static const originalIndisponivel = 'original_indisponivel';
  static const parametrosInvalidos = 'parametros_invalidos';
  static const pjeLimite = 'pje_limite';
  static const pjeIndisponivel = 'pje_indisponivel';
  static const semConexao = 'sem_conexao';
  static const tempoEsgotado = 'tempo_esgotado';
  static const semInternet = 'sem_internet';
  static const enderecoInvalido = 'endereco_invalido';
  static const respostaInvalida = 'resposta_invalida';
  static const erroServidor = 'erro_servidor';
}

abstract final class MensagensErro {
  static const semConexao = 'Servidor fora do ar ou endereço errado.';
  static const tempoEsgotado =
      'O servidor demorou demais para responder. Tente de novo.';
  static const chaveInvalida = 'Chave de acesso incorreta.';
  static const sessaoExpirada = 'Sua sessão expirou. Entre de novo.';
  static const naoEncontrado = 'Não encontrado.';
  static const dadosInvalidos = 'Dados inválidos.';
  static const pjeLimite = 'O PJe pediu para esperar. Tente em instantes.';
  static const pjeIndisponivel = 'O PJe está indisponível no momento.';
  static const enderecoInvalido = 'Endereço do servidor inválido.';
  static const respostaInvalida =
      'O servidor respondeu algo inesperado. Confira o endereço.';
  static const inesperado = 'Algo deu errado. Tente de novo.';
  static const precisaInternet =
      'Sem conexão. Isso precisa de internet; tente quando a conexão voltar.';
}

/// Converte qualquer erro em texto para o usuário.
String mensagemDeErro(Object erro) {
  if (erro is ApiException) return erro.mensagem;
  return MensagensErro.inesperado;
}
