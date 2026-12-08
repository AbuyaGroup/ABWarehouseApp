import 'package:material_ui/material_ui.dart';

import 'package:abwarehouse/auth_gate.dart';
import 'package:abwarehouse/app_theme.dart';

// Backend: abuya-portal (FastAPI). Alamatnya diatur di lib/api.dart
// lewat --dart-define=API_URL=...

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(
    debugShowCheckedModeBanner: false,
    // Theme global -- disamain sama design token web (css/style.css),
    // biar semua Scaffold/Button/TextField di app otomatis kena tanpa
    // perlu di-style manual satu-satu.
    theme: buildAppTheme(),
    home: const AuthGate(),
  );
}
