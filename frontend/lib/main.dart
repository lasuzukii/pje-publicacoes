import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app.dart';
import 'core/config_store.dart';
import 'core/formatos.dart';
import 'features/sessao/sessao_controller.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await iniciarFormatos();
  final prefs = await SharedPreferences.getInstance();
  final sessao = SessaoController(config: ConfigStore(prefs));
  runApp(PjeApp(sessao: sessao));
  sessao.iniciar();
}
