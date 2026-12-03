import 'package:flutter/material.dart';
import 'package:medtime/core/constants/colors.dart';

// Snackbar untuk menampilkan pesan sukses atau gagal di dalam aplikasi
void showSnackbar(
  BuildContext context,
  String message, {
  bool isError = false,
  Duration duration = const Duration(seconds: 3),
}) {
  // Bersihkan snackbar sebelumnya jika ada
  ScaffoldMessenger.of(context).clearSnackBars();
  // Tampilkan snackbar
  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(
      // Teks snackbar
      content: Text(
        message,
        style: const TextStyle(
          color: AppColors.surface,
          fontSize: 13,
          fontWeight: FontWeight.w600,
        ),
      ),
      // Warna latar belakang snackbar
      backgroundColor: isError ? AppColors.danger : AppColors.success,
      // Tipe snackbar melayang
      behavior: SnackBarBehavior.floating,
      // Bentuk snackbar dengan sudut melengkung
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      // Durasi tampilan snackbar
      duration: duration,
    ),
  );
}
