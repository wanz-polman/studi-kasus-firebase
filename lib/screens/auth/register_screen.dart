import 'dart:async';

import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import '../../core/constants/colors.dart';
import '../../core/utils/snackbar.dart';
import 'field.dart';

// Widget RegisterScreen
class RegisterScreen extends StatefulWidget {
  const RegisterScreen({super.key});

  @override
  State<RegisterScreen> createState() => _RegisterScreenState();
}

// State untuk RegisterScreen
class _RegisterScreenState extends State<RegisterScreen> {
  // Pengontrol input teks
  final _nameController = TextEditingController();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _confirmationController = TextEditingController();

  // Indikator loading dan visibilitas password
  bool _isLoading = false;
  bool _obscurePassword = true;
  bool _obscureConfirmation = true;

  // Fungsi untuk melakukan registrasi akun baru
  Future<void> _register() async {
    // Validasi input
    if (_nameController.text.isEmpty ||
        _emailController.text.isEmpty ||
        _passwordController.text.isEmpty ||
        _confirmationController.text.isEmpty) {
      showSnackbar(context, 'Semua field harus diisi!', isError: true);
      return;
    }
    if (_passwordController.text.length < 6) {
      showSnackbar(context, 'Password minimal 6 karakter!', isError: true);
      return;
    }
    if (_passwordController.text != _confirmationController.text) {
      showSnackbar(context, 'Password tidak sama!', isError: true);
      return;
    }

    // Indikator loading aktif
    setState(() => _isLoading = true);
    bool userCreated = false;

    try {
      // Daftarkan email dan password ke Firebase Authentication
      UserCredential userCredential = await FirebaseAuth.instance
          .createUserWithEmailAndPassword(
            email: _emailController.text.trim(),
            password: _passwordController.text.trim(),
          );

      User? user = userCredential.user;
      if (user != null) {
        userCreated = true;

        // Kirim email tautan ke inbox akun pengguna
        await user.sendEmailVerification();

        // Simpan data pengguna ke Firestore
        await FirebaseFirestore.instance
            .collection('users')
            .doc(user.uid)
            .set({
              'uid': user.uid,
              'nama': _nameController.text.trim(),
              'email': _emailController.text.trim(),
              'foto_profil': '',
              'fcm_token': '',
              'created_at': Timestamp.now(),
            })
            .timeout(
              const Duration(seconds: 10),
              onTimeout: () => throw TimeoutException(
                'Penyimpanan profil melewati batas waktu.',
              ),
            );
        // Perbarui nama tampilan profil internal akun Firebase
        await user.updateDisplayName(_nameController.text.trim());
      }

      if (mounted) {
        // Tampilkan dialog sukses registrasi dan instruksi verifikasi email
        showDialog(
          context: context,
          barrierDismissible: false,
          builder: (dialogContext) => AlertDialog(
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
                  'Registrasi Berhasil!',
                  style: TextStyle(
                    fontWeight: FontWeight.w500,
                    fontSize: 18,
                    color: AppColors.primary,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  'Link verifikasi dikirim ke\n${_emailController.text.trim()}\n\nCek email sebelum login.',
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: AppColors.accent, fontSize: 13),
                ),
              ],
            ),
            actions: [
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: () {
                    // Tutup dialog sukses
                    Navigator.of(dialogContext).pop();

                    if (mounted) {
                      // Kembali ke halaman login
                      Navigator.pop(context);
                    }
                  },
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
      String message = 'Terjadi kesalahan saat membuat akun (${e.code}).';
      if (e.code == 'configuration-not-found' ||
          e.code == 'operation-not-allowed') {
        message =
            'Firebase Authentication belum dikonfigurasi untuk project ini. '
            'Buka Firebase Console project medtime-66329, aktifkan '
            'Authentication, lalu nyalakan provider Email/Password.';
      } else if (e.code == 'email-already-in-use') {
        message = 'Email sudah terdaftar!';
      } else if (e.code == 'invalid-email') {
        message = 'Format email tidak valid!';
      } else if (e.code == 'weak-password') {
        message = 'Password terlalu lemah!';
      } else if (e.code == 'network-request-failed') {
        message =
            'Tidak ada koneksi internet. Periksa jaringan lalu coba lagi.';
      }
      if (mounted) {
        showSnackbar(context, message, isError: true);
      }
    } on FirebaseException catch (e) {
      debugPrint('Registrasi Firebase gagal (${e.code}): ${e.message}');
      final message = userCreated
          ? 'Akun sudah dibuat, tetapi proses penyimpanan profil gagal '
                '(${e.code}). Periksa koneksi dan Firestore Rules, lalu login '
                'kembali. Jangan daftar ulang.'
          : 'Firebase gagal memproses registrasi (${e.code}).';
      if (mounted) {
        showSnackbar(context, message, isError: true);
      }
    } on TimeoutException catch (e) {
      debugPrint('Registrasi timeout: $e');
      final message = userCreated
          ? 'Akun sudah dibuat, tetapi penyimpanan profil timeout. Periksa '
                'koneksi dan Firestore, lalu login kembali. Jangan daftar ulang.'
          : 'Koneksi timeout. Periksa jaringan lalu coba lagi.';
      if (mounted) {
        showSnackbar(context, message, isError: true);
      }
    } catch (e, stackTrace) {
      debugPrint('Registrasi gagal: $e\n$stackTrace');
      final message = userCreated
          ? 'Akun sudah dibuat, tetapi proses penyimpanan profil gagal. '
                'Coba login kembali dan jangan daftar ulang.'
          : 'Registrasi gagal. Coba lagi dan periksa koneksi internet.';
      if (mounted) {
        showSnackbar(context, message, isError: true);
      }
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  // Bangun tampilan halaman registrasi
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
                        'Buat akun baru',
                        style: TextStyle(
                          fontSize: 13,
                          color: AppColors.surface,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),

                // Form register
                Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    children: [
                      // Field nama lengkap
                      buildField(
                        label: 'NAMA LENGKAP',
                        icon: Icons.account_circle_outlined,
                        controller: _nameController,
                        hint: 'Masukkan nama lengkap',
                      ),
                      const SizedBox(height: 14),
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
                        hint: 'Minimal 6 karakter',
                        isPassword: true,
                        obscure: _obscurePassword,
                        onToggle: () => setState(
                          () => _obscurePassword = !_obscurePassword,
                        ),
                      ),
                      const SizedBox(height: 14),
                      // Field konfirmasi password
                      buildField(
                        label: 'KONFIRMASI PASSWORD',
                        icon: Icons.shield_outlined,
                        controller: _confirmationController,
                        hint: 'Ulangi password',
                        isPassword: true,
                        obscure: _obscureConfirmation,
                        onToggle: () => setState(
                          () => _obscureConfirmation = !_obscureConfirmation,
                        ),
                      ),
                      const SizedBox(height: 22),

                      // Tombol daftar
                      SizedBox(
                        width: double.infinity,
                        height: 46,
                        child: ElevatedButton.icon(
                          onPressed: _isLoading ? null : _register,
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
                                  Icons.person_add_outlined,
                                  color: AppColors.surface,
                                  fontWeight: FontWeight.w700,
                                  size: 20,
                                ),
                          label: Text(
                            _isLoading ? 'Mendaftarkan...' : 'Daftar sekarang',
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

                      // Link ke login
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          const Text(
                            'Sudah punya akun? ',
                            style: TextStyle(
                              fontSize: 13,
                              color: AppColors.accent,
                            ),
                          ),
                          GestureDetector(
                            onTap: () => Navigator.pop(context),
                            child: const Text(
                              'Masuk di sini',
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

                // Footer halaman register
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
