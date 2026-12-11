import 'package:intl/date_symbol_data_local.dart';
import 'package:intl/intl.dart';

const localeApp = 'pt_BR';

/// Carrega os nomes de meses e dias em português. Chame antes de [runApp].
Future<void> iniciarFormatos() => initializeDateFormatting(localeApp);

DateTime soData(DateTime d) => DateTime(d.year, d.month, d.day);

/// `AAAA-MM-DD`, formato de data do contrato da API.
String dataApi(DateTime d) => DateFormat('yyyy-MM-dd').format(d);

/// Lê `AAAA-MM-DD` como data local (meia-noite).
DateTime lerDataApi(String s) {
  final p = s.split('T').first.split('-').map(int.parse).toList();
  return DateTime(p[0], p[1], p[2]);
}

DateTime? lerDataHora(Object? s) =>
    s is String && s.isNotEmpty ? DateTime.tryParse(s)?.toLocal() : null;

String dataCurta(DateTime d) => DateFormat('dd/MM/yyyy', localeApp).format(d);

String dataLonga(DateTime d) =>
    DateFormat("EEEE, d 'de' MMMM 'de' y", localeApp).format(d);

String dataHora(DateTime d) =>
    DateFormat("dd/MM/yyyy 'às' HH:mm", localeApp).format(d);

String hora(DateTime d) => DateFormat('HH:mm', localeApp).format(d);

/// "Hoje", "Ontem" ou a data curta.
String dataAmigavel(DateTime d, {DateTime? agora}) {
  final hoje = soData(agora ?? DateTime.now());
  final dia = soData(d);
  final diff = hoje.difference(dia).inDays;
  if (diff == 0) return 'Hoje';
  if (diff == 1) return 'Ontem';
  return dataCurta(d);
}

String periodo(DateTime? inicio, DateTime? fim) {
  if (inicio == null && fim == null) return 'Qualquer data';
  if (inicio != null && fim != null) {
    if (soData(inicio) == soData(fim)) return dataCurta(inicio);
    return '${dataCurta(inicio)} a ${dataCurta(fim)}';
  }
  if (inicio != null) return 'Desde ${dataCurta(inicio)}';
  return 'Até ${dataCurta(fim!)}';
}

/// "1 publicação", "3 publicações".
String plural(int n, String singular, String pluralForma) =>
    '$n ${n == 1 ? singular : pluralForma}';
