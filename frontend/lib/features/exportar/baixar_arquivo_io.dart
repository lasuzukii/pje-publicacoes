import 'dart:io';

import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import 'baixar_arquivo.dart';
import 'salvar_arquivo_io.dart';

const _canal = MethodChannel('dignissimo/downloads');

/// "Baixar": no Android grava direto na pasta Downloads (sem a aba de
/// compartilhar); no computador abre "Salvar como"; no iPhone, que não tem
/// pasta Downloads, usa o "Salvar em Arquivos" do sistema.
/// Devolve null se a pessoa cancelou.
Future<ArquivoBaixado?> baixarArquivo(
  List<int> bytes,
  String nome,
  String tipo,
) async {
  final dados = bytes is Uint8List ? bytes : Uint8List.fromList(bytes);
  if (Platform.isAndroid) {
    final r = await _canal.invokeMapMethod<String, Object?>('salvar', {
      'nome': nome,
      'tipo': tipo,
      'bytes': dados,
    });
    if (r != null) {
      final uri = r['uri'] as String;
      return ArquivoBaixado(
        'Downloads/${r['nome'] ?? nome}',
        abrir: () async =>
            await _canal.invokeMethod<bool>('abrir', {
              'uri': uri,
              'tipo': tipo,
            }) ??
            false,
      );
    }
    // Android 9 ou anterior: cai no menu do sistema.
  }
  final onde = await salvarArquivo(dados, nome, tipo);
  if (onde == null) return null;
  final desktop = Platform.isWindows || Platform.isMacOS || Platform.isLinux;
  return ArquivoBaixado(
    onde,
    abrir: desktop ? () => launchUrl(Uri.file(onde)) : null,
  );
}
