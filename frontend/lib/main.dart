import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app.dart';
import 'core/armazenamento_local.dart';
import 'core/config_store.dart';
import 'core/formatos.dart';
import 'features/sessao/sessao_controller.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await iniciarFormatos();
  final prefs = await SharedPreferences.getInstance();
  final armazenamento = await ArmazenamentoHive.abrir();
  final sessao = SessaoController(
    config: ConfigStore(prefs),
    armazenamento: armazenamento,
  );
  runApp(PjeApp(sessao: sessao, abertura: true));
  sessao.iniciar();
}
