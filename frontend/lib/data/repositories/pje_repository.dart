import 'dart:typed_data';

import '../models/acompanhamento.dart';
import '../models/processo_datajud.dart';
import '../models/filtros.dart';
import '../models/pasta.dart';
import '../models/perfil.dart';
import '../models/respostas.dart';
import '../models/publicacao.dart';

/// Tudo que as telas podem pedir ao servidor. As telas só conhecem esta
/// interface: [HttpPjeRepository] fala com o backend de verdade e
/// [FakePjeRepository] simula (modo demonstração e testes).
///
/// Erros chegam como `ApiException` (core/erros.dart).
abstract interface class PjeRepository {
  Future<Saude> saude({bool verificarPje = false});

  Future<List<Perfil>> listarPerfis();
  Future<Perfil> obterPerfil(int id);
  Future<Perfil> criarPerfil(PerfilEntrada entrada, {bool sincronizar = true});
  Future<Perfil> atualizarPerfil(int id, PerfilEntrada entrada);
  Future<void> excluirPerfil(int id);

  /// Nome do advogado como aparece no Diário (pela OAB; `uf` pode ser "").
  /// Nulo se não achar.
  Future<OabEncontrada?> nomePelaOab(String numero, String uf);

  /// Foto do advogado (data: URL ou https); nula tira a foto.
  Future<Perfil> mudarFotoDoPerfil(int id, String? foto);

  /// Lê o Diário dos últimos `dias`. Com `desdeAviso`, o servidor ignora
  /// `dias` e lê tudo o que saiu desde o último aviso diário até agora
  /// (botão de atualizar das Últimas 24h).
  Future<Sincronizacao> sincronizar(
    int perfilId, {
    int dias = 30,
    bool desdeAviso = false,
  });

  Future<Pagina> listarPublicacoes(
    int perfilId,
    FiltroPublicacoes filtro, {
    int pagina = 1,
    int itensPorPagina = 20,
  });
  Future<Publicacao> obterPublicacao(int perfilId, int publicacaoId);
  Future<Publicacao> atualizarPublicacao(
    int perfilId,
    int publicacaoId, {
    bool? lida,
    bool? favorita,
    String? nota,
  });
  Future<Publicacao> salvarPublicacao(int perfilId, int publicacaoId);

  /// Corrige a data final do prazo (feriado etc.); nulo volta para a
  /// calculada a partir do texto.
  Future<Publicacao> editarDataDoPrazo(
    int perfilId,
    int publicacaoId,
    DateTime? data,
  );

  /// Marca que o prazo (a data que está valendo) foi conferido e está certo;
  /// `false` desfaz. Mudar a data tira a confirmação.
  Future<Publicacao> confirmarPrazo(
    int perfilId,
    int publicacaoId,
    bool confirmado,
  );
  Future<int> marcarTodasLidas(int perfilId, {DateTime? data});

  /// Define a lista completa de pastas da publicação (qualquer pasta já a
  /// deixa salva; funciona com item da busca ao vivo).
  Future<Publicacao> definirPastas(
    int perfilId,
    int publicacaoId,
    List<int> pastas,
  );

  Future<List<Pasta>> listarPastas(int perfilId);
  Future<Pasta> criarPasta(int perfilId, String nome, {String cor = ''});
  Future<Pasta> atualizarPasta(
    int perfilId,
    int pastaId, {
    required String nome,
    String cor = '',
  });
  Future<void> excluirPasta(int perfilId, int pastaId);

  /// Salvas > Processos. Acompanhar faz o servidor ler o Diário daquele
  /// processo (último ano) e, depois, a cada leitura do advogado.
  Future<List<ProcessoAcompanhado>> listarProcessos(int perfilId);
  Future<ProcessoAcompanhado> acompanharProcesso(int perfilId, String numero);
  Future<void> deixarDeAcompanharProcesso(int perfilId, String numero);

  /// Situação do processo (ficha do detalhe): vale para o escritório todo.
  Future<SituacaoProcesso> situacaoDoProcesso(int perfilId, String numero);
  Future<SituacaoProcesso> definirSituacao(
    int perfilId,
    SituacaoProcesso situacao,
  );

  /// Dados do processo no DataJud (CNJ): distribuição, assuntos, grau,
  /// sigilo e andamentos. Lento: com `situacao = buscando`, perguntar de novo.
  Future<ProcessoDatajud> processoNoDatajud(
    String numero, {
    bool atualizar = false,
  });

  /// Salvas > Clientes: a parte e os processos em que ela aparece e o
  /// advogado atua.
  Future<List<ClienteAcompanhado>> listarClientes(int perfilId);
  Future<ClienteAcompanhado> acompanharCliente(int perfilId, String nome);
  Future<void> deixarDeAcompanharCliente(int perfilId, int clienteId);

  Future<Resumo> resumo(int perfilId, {DateTime? data, bool todosMeus = false});

  /// Sem `data`: manda só o que chegou desde o último aviso diário (tela de novidades).
  Future<Resumo> enviarResumo(
    int perfilId, {
    DateTime? data,
    bool todosMeus = false,
  });

  /// Busca ao vivo no PJe, feita pelo servidor no Brasil.
  Future<Pagina> buscarNoPje(
    FiltroBusca filtro, {
    int? perfilId,
    int pagina = 1,
  });

  /// Encaminha a publicação por e-mail, na voz do estagiário (texto completo,
  /// anotação e, se [incluirAnexos], os anexos).
  Future<void> encaminharPorEmail(
    int perfilId,
    int publicacaoId, {
    required String para,
    String mensagem = '',
    bool incluirAnexos = true,
  });

  /// Anexa foto ou documento (até 10 MB) à anotação [anotacaoId] (ou à
  /// publicação, em servidor antigo). Guarda a publicação no perfil.
  Future<Anexo> anexar(
    int perfilId,
    int publicacaoId, {
    required String nome,
    required List<int> bytes,
    required String tipo,
    int? anotacaoId,
  });

  /// Nova anotação (com data e autor, a conta logada). Guarda a publicação
  /// no perfil. Servidor antigo: 404/405 (use `nota` em [atualizarPublicacao]).
  /// [mencoes]: ids de conta (ex. "u_12") dos colegas do escritório citados
  /// com @; cada um recebe uma notificação. Publicação que é só de um colega
  /// recebe a anotação no perfil dele (o servidor decide).
  Future<Anotacao> criarAnotacao(
    int perfilId,
    int publicacaoId,
    String texto, {
    List<String> mencoes = const [],
  });
  Future<Anotacao> editarAnotacao(
    int perfilId,
    int publicacaoId,
    int anotacaoId,
    String texto, {
    List<String> mencoes = const [],
  });

  /// Apaga a anotação e os anexos dela.
  Future<void> excluirAnotacao(int perfilId, int publicacaoId, int anotacaoId);
  Future<Uint8List> baixarAnexo(int perfilId, int publicacaoId, int anexoId);
  Future<void> excluirAnexo(int perfilId, int publicacaoId, int anexoId);

  /// PDF oficial da comunicação, baixado pelo servidor. Lança [ApiException]
  /// com `original_indisponivel` quando não existe.
  Future<Uint8List> baixarOriginal(int perfilId, int publicacaoId);

  /// Envia um e-mail de teste (confere a configuração de SMTP do servidor).
  Future<void> enviarEmailTeste(String para);
}
