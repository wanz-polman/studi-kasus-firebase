import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:google_fonts/google_fonts.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'firebase_options.dart';
import '../core/constants/colors.dart';
import 'screens/auth/login_screen.dart';
import 'screens/main/main_screen.dart';
import 'package:intl/date_symbol_data_local.dart';

// Fungsi main untuk menjalankan aplikasi Flutter
void main() async {
  // Pastikan framework Flutter binding siap digunakan
  WidgetsFlutterBinding.ensureInitialized();

  // Inisialisasi Firebase
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);

  if (kIsWeb) {
    FirebaseFirestore.instance.settings = const Settings(
      webExperimentalAutoDetectLongPolling: true,
    );
  }

  // Inisialisasi data format tanggal
  await initializeDateFormatting('id', null);

  // Jalankan widget root aplikasi
  runApp(const MyApp());
}

// Widget root aplikasi
class MyApp extends StatelessWidget {
  const MyApp({super.key});

  // Fungsi untuk memeriksa status login sekaligus jeda minimal 5 detik
  Future<User?> _checkAuthAndShowSplash() async {
    // Jalankan pengecekan auth Firebase dan Timer secara bersamaan
    final List<dynamic> results = await Future.wait([
      FirebaseAuth.instance.authStateChanges().first,
      Future.delayed(const Duration(seconds: 5)),
    ]);

    // Kembalikan hasil dari pengecekan Firebase Auth
    return results[0] as User?;
  }

  // Membangun widget aplikasi
  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      // Judul aplikasi pada task manager
      title: 'MedTime',
      // Tidak menampilkan banner debug
      debugShowCheckedModeBanner: false,
      // Tema aplikasi
      theme: ThemeData(
        textTheme: GoogleFonts.poppinsTextTheme(),
        colorSchemeSeed: AppColors.primary,
        useMaterial3: true,
      ),
      // Halaman awal aplikasi
      home: FutureBuilder<User?>(
        future: _checkAuthAndShowSplash(),
        builder: (context, snapshot) {
          // Selama proses menunggu, tampilkan splash screen
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const SplashScreen();
          }

          // Setelah 5 detik, baru cek status login
          if (snapshot.hasData && snapshot.data != null) {
            return const MainScreen();
          }

          // Jika tidak ada data user, arahkan ke halaman login
          return const LoginScreen();
        },
      ),
    );
  }
}

// Widget SplashScreen
class SplashScreen extends StatelessWidget {
  const SplashScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.primaryLight,
      body: SafeArea(
        child: Stack(
          children: [
            Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  // Logo MedTime berupa ikon
                  Container(
                    padding: const EdgeInsets.all(20),
                    // Dekorasi
                    decoration: BoxDecoration(
                      color: Colors.white,
                      shape: BoxShape.circle,
                      boxShadow: [
                        BoxShadow(
                          color: AppColors.primary.withValues(alpha: 0.1),
                          blurRadius: 10,
                          offset: const Offset(0, 10),
                        ),
                      ],
                    ),
                    // Ikon
                    child: const Icon(
                      Icons.vaccines_outlined,
                      size: 72,
                      color: AppColors.primary,
                    ),
                  ),
                  const SizedBox(height: 20),

                  // Nama aplikasi
                  Text(
                    'MedTime',
                    style: GoogleFonts.poppins(
                      fontSize: 28,
                      fontWeight: FontWeight.bold,
                      color: AppColors.primary,
                      letterSpacing: 1.2,
                    ),
                  ),
                  const SizedBox(height: 5),

                  // Slogan aplikasi
                  Text(
                    'Tepat Waktu, Tepat Dosis, Sehat Selalu',
                    textAlign: TextAlign.center,
                    style: GoogleFonts.poppins(
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                      color: AppColors.primary.withValues(alpha: 0.7),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
