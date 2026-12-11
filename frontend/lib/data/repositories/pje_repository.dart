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
  Future<Sincronizacao> sincronizar(int perfilId, {int dias = 30});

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
  Future<int> marcarTodasLidas(int perfilId, {DateTime? data});

  /// Define a lista completa de pastas da publicação (qualquer pasta já a
  /// deixa salva; funciona com item da busca ao vivo).
  Future<Publicacao> definirPastas(
      int perfilId, int publicacaoId, List<int> pastas);

  Future<List<Pasta>> listarPastas(int perfilId);
  Future<Pasta> criarPasta(int perfilId, String nome, {String cor = ''});
  Future<Pasta> atualizarPasta(int perfilId, int pastaId,
      {required String nome, String cor = ''});
  Future<void> excluirPasta(int perfilId, int pastaId);

  Future<Resumo> resumo(int perfilId, {DateTime? data});
  Future<Resumo> enviarResumo(int perfilId, {DateTime? data});

  /// Busca ao vivo no PJe, feita pelo servidor no Brasil.
  Future<Pagina> buscarNoPje(FiltroBusca filtro, {int? perfilId, int pagina = 1});

  /// Envia um e-mail de teste (confere a configuração de SMTP do servidor).
  Future<void> enviarEmailTeste(String para);
}
