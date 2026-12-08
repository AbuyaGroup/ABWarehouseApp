import 'package:material_ui/material_ui.dart';

import 'package:abwarehouse/api.dart';
import 'package:abwarehouse/app_theme.dart';
import 'package:abwarehouse/login_dc.dart';
import 'package:abwarehouse/home_page.dart';

/// Gerbang utama app. Pulihin sesi login yang tersimpan, lalu dengerin
/// status login -- begitu login/logout (termasuk dikeluarin otomatis),
/// otomatis switch antara LoginDcPage & HomePage.
class AuthGate extends StatefulWidget {
  const AuthGate({super.key});

  @override
  State<AuthGate> createState() => _AuthGateState();
}

class _AuthGateState extends State<AuthGate> {
  late final Future<void> _restore = Api.instance.restore();

  @override
  void initState() {
    super.initState();
    Api.instance.user.addListener(_onUserChanged);
  }

  @override
  void dispose() {
    Api.instance.user.removeListener(_onUserChanged);
    super.dispose();
  }

  /// Kalau dikeluarin (logout / sesi gak bisa dipulihin) waktu lagi di
  /// halaman lain (mis. Scanner), tutup semua halaman biar balik ke login.
  void _onUserChanged() {
    if (Api.instance.user.value == null && mounted) {
      Navigator.of(context).popUntil((r) => r.isFirst);
    }
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<void>(
      future: _restore,
      builder: (context, snap) {
        if (snap.connectionState != ConnectionState.done) {
          return const Scaffold(
            backgroundColor: AppColors.surface,
            body: Center(
              child: CircularProgressIndicator(color: AppColors.primary),
            ),
          );
        }
        return ValueListenableBuilder<Map<String, dynamic>?>(
          valueListenable: Api.instance.user,
          builder: (context, user, _) =>
              user != null ? const HomePage() : const LoginDcPage(),
        );
      },
    );
  }
}
