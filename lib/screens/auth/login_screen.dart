import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../../core/constants/colors.dart';
import 'register_screen.dart';
import '../main/main_screen.dart';
import '../../core/utils/snackbar.dart';
import 'field.dart';

// Widget LoginScreen
class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

// State untuk LoginScreen
class _LoginScreenState extends State<LoginScreen> {
  // Pengontrol teks input, status loading, dan visibilitas password
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  bool _isLoading = false;
  bool _obscurePassword = true;

  // Login dengan email dan password
  Future<void> _login() async {
    // Validasi input
    if (_emailController.text.isEmpty || _passwordController.text.isEmpty) {
      showSnackbar(context, 'Semua field harus diisi!', isError: true);
      return;
    }

    // Indikator loading aktif
    setState(() => _isLoading = true);

    try {
      // Kirim permintaan masuk ke Firebase Authentication
      UserCredential userCredential = await FirebaseAuth.instance
          .signInWithEmailAndPassword(
            email: _emailController.text.trim(),
            password: _passwordController.text.trim(),
          );

      User? user = userCredential.user;

      // Cek apakah email sudah diverifikasi
      if (user != null && !user.emailVerified) {
        // Jika belum diverifikasi, keluar dari aplikasi
        await FirebaseAuth.instance.signOut();
        setState(() => _isLoading = false);
        if (mounted) {
          showSnackbar(
            context,
            'Email belum diverifikasi! Cek inbox kamu.',
            isError: true,
          );
        }
        return;
      }

      // Indikator loading nonaktif
      setState(() => _isLoading = false);

      if (mounted) {
        // Navigasi ke MainScreen
        Navigator.pushReplacement(
          context,
          MaterialPageRoute(builder: (context) => const MainScreen()),
        );
        // Snackbar sukses
        showSnackbar(context, 'Login berhasil!', isError: false);
      }
    } on FirebaseAuthException catch (e) {
      // Indikator loading nonaktif
      setState(() => _isLoading = false);

      // Pesan kesalahan berdasarkan kode error
      String message = 'Terjadi kesalahan';
      if (e.code == 'user-not-found') {
        message = 'Akun tidak ditemukan!';
      } else if (e.code == 'wrong-password' || e.code == 'invalid-credential') {
        message = 'Email atau password salah!';
      } else if (e.code == 'invalid-email') {
        message = 'Format email tidak valid!';
      } else if (e.code == 'user-disabled') {
        message = 'Akun ini telah dinonaktifkan.';
      } else if (e.code == 'too-many-requests') {
        message = 'Terlalu banyak percobaan. Coba lagi nanti.';
      } else if (e.code == 'network-request-failed') {
        message = 'Tidak ada koneksi internet.';
      }

      // Snackbar gagal
      if (mounted) {
        showSnackbar(context, message, isError: true);
      }
    }
  }

  // Reset password
  Future<void> _resetPassword() async {
    // Validasi input
    if (_emailController.text.trim().isEmpty) {
      showSnackbar(context, 'Masukkan email terlebih dahulu!', isError: true);
      return;
    }

    try {
      // Minta Firebase mengirim tautan reset password ke email
      await FirebaseAuth.instance.sendPasswordResetEmail(
        email: _emailController.text.trim(),
      );
      if (mounted) {
        // Dialog sukses
        showDialog(
          context: context,
          builder: (context) => AlertDialog(
            backgroundColor: AppColors.surface,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
            ),
            title: const Icon(
              Icons.mark_email_read_outlined,
              color: AppColors.primary,
              size: 56,
            ),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text(
                  'Email Terkirim!',
                  style: TextStyle(
                    fontWeight: FontWeight.w500,
                    fontSize: 18,
                    color: AppColors.primary,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  'Link reset password dikirim ke\n${_emailController.text.trim()}\n\nCek inbox atau folder spam.',
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: AppColors.accent, fontSize: 13),
                ),
              ],
            ),
            actions: [
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: () => Navigator.pop(context),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.primary,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(8),
                    ),
                  ),
                  child: const Text(
                    'OK, Mengerti',
                    style: TextStyle(color: AppColors.surface),
                  ),
                ),
              ),
            ],
          ),
        );
      }
    } on FirebaseAuthException catch (e) {
      // Tangani kesalahan saat pengiriman email pemulihan gagal
      String message = 'Gagal mengirim email reset.';
      if (e.code == 'user-not-found') message = 'Email tidak terdaftar!';
      if (mounted) {
        showSnackbar(context, message, isError: true);
      }
    }
  }

  // Bangun tampilan halaman login
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.primaryLight,
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Container(
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: AppColors.primaryLight),
            ),
            child: Column(
              children: [
                // Header biru (nama aplikasi dan keterangan halaman)
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(
                    vertical: 32,
                    horizontal: 24,
                  ),
                  decoration: const BoxDecoration(
                    color: AppColors.primary,
                    borderRadius: BorderRadius.vertical(
                      top: Radius.circular(16),
                    ),
                  ),
                  child: Column(
                    children: [
                      Container(
                        width: 56,
                        height: 56,
                        decoration: BoxDecoration(
                          color: AppColors.surface.withValues(alpha: 0.15),
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: const Icon(
                          Icons.vaccines_outlined,
                          size: 28,
                          color: AppColors.surface,
                        ),
                      ),
                      const SizedBox(height: 12),
                      const Text(
                        'MedTime',
                        style: TextStyle(
                          fontSize: 22,
                          fontWeight: FontWeight.w700,
                          color: AppColors.surface,
                          letterSpacing: 0.3,
                        ),
                      ),
                      const SizedBox(height: 4),
                      const Text(
                        'Masuk ke akun kamu',
                        style: TextStyle(
                          fontSize: 13,
                          color: AppColors.surface,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),

                // Form login
                Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    children: [
                      // Field email
                      buildField(
                        label: 'EMAIL',
                        icon: Icons.alternate_email,
                        controller: _emailController,
                        hint: 'contoh@email.com',
                        keyboard: TextInputType.emailAddress,
                      ),
                      const SizedBox(height: 14),
                      // Field password
                      buildField(
                        label: 'PASSWORD',
                        icon: Icons.shield_outlined,
                        controller: _passwordController,
                        hint: 'Masukkan password',
                        isPassword: true,
                        obscure: _obscurePassword,
                        onToggle: () => setState(
                          () => _obscurePassword = !_obscurePassword,
                        ),
                      ),

                      // Lupa password
                      Align(
                        alignment: Alignment.centerRight,
                        child: TextButton(
                          onPressed: _resetPassword,
                          style: TextButton.styleFrom(
                            foregroundColor: AppColors.accent,
                            padding: const EdgeInsets.only(top: 4),
                            minimumSize: Size.zero,
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          ),
                          child: const Text(
                            'Lupa password?',
                            style: TextStyle(fontSize: 12),
                          ),
                        ),
                      ),

                      const SizedBox(height: 8),

                      // Tombol masuk
                      SizedBox(
                        width: double.infinity,
                        height: 46,
                        child: ElevatedButton.icon(
                          onPressed: _isLoading ? null : _login,
                          icon: _isLoading
                              ? const SizedBox(
                                  width: 18,
                                  height: 18,
                                  child: CircularProgressIndicator(
                                    color: AppColors.surface,
                                    strokeWidth: 2,
                                  ),
                                )
                              : const Icon(
                                  Icons.login_outlined,
                                  color: AppColors.surface,
                                  fontWeight: FontWeight.w700,
                                  size: 20,
                                ),
                          label: Text(
                            _isLoading ? 'Masuk...' : 'Masuk',
                            style: const TextStyle(
                              color: AppColors.surface,
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppColors.primary,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(8),
                            ),
                            elevation: 0,
                          ),
                        ),
                      ),

                      // Divider
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 16),
                        child: Row(
                          children: const [
                            Expanded(
                              child: Divider(color: AppColors.primaryLight),
                            ),
                            Padding(
                              padding: EdgeInsets.symmetric(horizontal: 10),
                              child: Text(
                                'atau',
                                style: TextStyle(
                                  fontSize: 12,
                                  color: AppColors.accent,
                                ),
                              ),
                            ),
                            Expanded(
                              child: Divider(color: AppColors.primaryLight),
                            ),
                          ],
                        ),
                      ),

                      // Link ke register
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          const Text(
                            'Belum punya akun? ',
                            style: TextStyle(
                              fontSize: 13,
                              color: AppColors.accent,
                            ),
                          ),
                          GestureDetector(
                            onTap: () => Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) => const RegisterScreen(),
                              ),
                            ),
                            child: const Text(
                              'Daftar di sini',
                              style: TextStyle(
                                fontSize: 13,
                                color: AppColors.primary,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),

                // Footer halaman login
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 24,
                    vertical: 12,
                  ),
                  decoration: const BoxDecoration(
                    border: Border(
                      top: BorderSide(color: AppColors.primaryLight),
                    ),
                  ),
                  child: const Row(
                    children: [
                      Icon(
                        Icons.lock_outline,
                        size: 13,
                        fontWeight: FontWeight.w600,
                        color: AppColors.accent,
                      ),
                      SizedBox(width: 6),
                      Text(
                        'Data kamu dilindungi Firebase Authentication',
                        style: TextStyle(
                          fontSize: 10,
                          color: AppColors.accent,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
