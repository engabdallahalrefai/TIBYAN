import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:flutter/material.dart';
import 'core/constants/app_constants.dart';
import 'core/theme/app_theme.dart';
import 'features/auth/screens/login_screen.dart';
import 'features/mushaf/screens/quran_engine_preview_screen.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const TibyanApp());
}

class TibyanApp extends StatelessWidget {
  const TibyanApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: AppConstants.appName,
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light,
      home: kDebugMode && const bool.fromEnvironment('TIBYAN_QVP_PREVIEW')
          ? const QuranEnginePreviewScreen()
          : const LoginScreen(),
    );
  }
}
