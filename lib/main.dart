import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'screens/home_screen.dart';
import 'services/session_logger.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  await SystemChrome.setPreferredOrientations([
    DeviceOrientation.portraitUp,
  ]);

  _removeOldLoginDatabase();
  runApp(const FitLingoApp());
}

// stergem baza de date cu conturi ramasa de la versiunea veche cu login
void _removeOldLoginDatabase() {
  try {
    if (!Platform.isIOS) return;
    final docs = SessionLogger.documentsPath();
    for (final name in ['fitlingo.db', 'fitlingo.db-journal', 'fitlingo.db-wal', 'fitlingo.db-shm']) {
      final f = File('$docs/$name');
      if (f.existsSync()) f.deleteSync();
    }
  } catch (_) {}
}

class FitLingoApp extends StatelessWidget {
  const FitLingoApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'ACIO Lite',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        brightness: Brightness.dark,
        scaffoldBackgroundColor: const Color(0xFF0F172A),
        primaryColor: const Color(0xFF06B6D4),
        colorScheme: const ColorScheme.dark(
          primary: Color(0xFF06B6D4),
          secondary: Color(0xFFFACC15),
          surface: Color(0xFF1E293B),
        ),
        appBarTheme: const AppBarTheme(
          backgroundColor: Colors.transparent,
          elevation: 0,
          foregroundColor: Colors.white,
        ),
        snackBarTheme: SnackBarThemeData(
          backgroundColor: const Color(0xFF1E293B),
          contentTextStyle: const TextStyle(color: Colors.white),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
          behavior: SnackBarBehavior.floating,
        ),
        useMaterial3: true,
      ),
      home: const HomeScreen(),
    );
  }
}
