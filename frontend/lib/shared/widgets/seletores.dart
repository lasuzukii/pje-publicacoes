import 'package:material_ui/material_ui.dart';

import '../../core/constantes.dart';
import '../../core/formatos.dart';

/// Escolhe um período (De/Até). O seletor já impede De > Até.
Future<DateTimeRange?> escolherPeriodo(
  BuildContext context, {
  DateTime? inicio,
  DateTime? fim,
  int? maxDias,
}) {
  final hoje = soData(DateTime.now());
  return showDateRangePicker(
    context: context,
    firstDate: DateTime(hoje.year - 5),
    lastDate: hoje,
    initialDateRange: inicio != null && fim != null
        ? DateTimeRange(start: inicio, end: fim)
        : null,
    helpText: maxDias == null
        ? 'Escolha o período'
        : 'Período (até $maxDias dias sem outro filtro)',
    saveText: 'Aplicar',
  );
}

/// Lista de tribunais com "Todos". Devolve '' para todos, null se cancelou.
Future<String?> escolherTribunal(BuildContext context, String atual) {
  return showDialog<String>(
    context: context,
    builder: (ctx) => SimpleDialog(
      title: const Text('Tribunal'),
      children: [
        SizedBox(
          width: 320,
          height: 420,
          child: ListView(
            children: [
              RadioGroup<String>(
                groupValue: atual,
                onChanged: (v) => Navigator.pop(ctx, v),
                child: Column(
                  children: [
                    const RadioListTile(value: '', title: Text('Todos')),
                    for (final t in Constantes.tribunais)
                      RadioListTile(value: t, title: Text(t)),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    ),
  );
}
