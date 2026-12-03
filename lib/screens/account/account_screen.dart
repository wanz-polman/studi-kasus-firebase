import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import '../../core/constants/colors.dart';
import '../../core/utils/snackbar.dart';
import 'dart:convert';
import 'dart:async';
import 'edit_profile_screen.dart';
import '../auth/login_screen.dart';

// Widget AccountScreen
class AccountScreen extends StatefulWidget {
  const AccountScreen({super.key});

  @override
  State<AccountScreen> createState() => _AccountScreenState();
}

// State untuk AccountScreen
class _AccountScreenState extends State<AccountScreen> {
  // Variabel untuk menyimpan data pengguna dalam bentuk map
  Map<String, dynamic>? _userData;

  // Variabel penyimpan indikator loading
  bool _isLoading = true;

  // Variabel untuk menyimpan langganan Stream agar bisa dibatalkan saat dispose
  StreamSubscription<DocumentSnapshot>? _userSubscription;

  @override
  void initState() {
    super.initState();
    // Panggil fungsi untuk mendengarkan perubahan data pengguna secara realtime
    _listenToUserData();
  }

  @override
  void dispose() {
    // Batalkan langganan stream untuk mencegah kebocoran memori
    _userSubscription?.cancel();
    super.dispose();
  }

  // Fungsi untuk mendengarkan data pengguna dari Firestore secara Realtime
  void _listenToUserData() {
    try {
      final currentUser = FirebaseAuth.instance.currentUser;
      if (currentUser != null) {
        // Menggunakan snapshots() agar data langsung terupdate
        _userSubscription = FirebaseFirestore.instance
            .collection('users')
            .doc(currentUser.uid)
            .snapshots()
            .listen(
              (docSnapshot) {
                if (docSnapshot.exists) {
                  if (mounted) {
                    setState(() {
                      _userData = docSnapshot.data();
                      // Indikator loading dinonaktifkan
                      _isLoading = false;
                    });
                  }
                } else {
                  if (mounted) {
                    setState(() => _isLoading = false);
                  }
                }
              },
              onError: (e) {
                debugPrint("Error mengambil data profil: $e");
                if (mounted) {
                  setState(() => _isLoading = false);
                }
              },
            );
      } else {
        if (mounted) {
          setState(() => _isLoading = false);
        }
      }
    } catch (e) {
      debugPrint("Error menginisialisasi listener data profil: $e");
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  // Fungsi untuk mengubah format tanggal menjadi string
  String _formatDate(dynamic dateData) {
    if (dateData == null) return '-';
    if (dateData is Timestamp) {
      DateTime dt = dateData.toDate();
      return "${dt.day}-${dt.month}-${dt.year}";
    }
    return dateData.toString();
  }

  // Bangun tampilan halaman account
  @override
  Widget build(BuildContext context) {
    // Jika sedang memuat data, tampilkan loading
    if (_isLoading) {
      return const Scaffold(
        backgroundColor: AppColors.primaryLight,
        body: Center(
          child: CircularProgressIndicator(color: AppColors.primary),
        ),
      );
    }

    // Jika data pengguna tidak tersedia, tampilkan pesan error
    if (_userData == null) {
      return const Scaffold(
        backgroundColor: AppColors.primaryLight,
        body: Center(child: Text("Gagal memuat profil pengguna.")),
      );
    }

    // Variabel untuk memeriksa apakah ada foto profil
    final hasProfileImage =
        _userData!['foto_profil'] != null &&
        _userData!['foto_profil'].toString().isNotEmpty;

    // Jika ada data, bangun tampilan halaman account
    return Scaffold(
      backgroundColor: AppColors.primaryLight,
      body: Column(
        children: [
          Container(
            width: double.infinity,
            padding: const EdgeInsets.only(
              top: 70,
              bottom: 32,
              left: 24,
              right: 24,
            ),
            decoration: const BoxDecoration(
              color: AppColors.primary,
              borderRadius: BorderRadius.vertical(bottom: Radius.circular(24)),
            ),
            child: Column(
              children: [
                // Gambar profil pengguna
                Container(
                  width: 115,
                  height: 115,
                  decoration: BoxDecoration(
                    color: AppColors.surface.withValues(alpha: 0.2),
                    shape: BoxShape.circle,
                    border: Border.all(color: AppColors.surface, width: 3),
                    image: hasProfileImage
                        ? DecorationImage(
                            // Jika ada Base64 foto profil, tampilkan foto profil
                            image: MemoryImage(
                              base64Decode(_userData!['foto_profil']),
                            ),
                            fit: BoxFit.cover,
                          )
                        : null,
                  ),
                  // Jika tidak ada foto profil
                  child: hasProfileImage
                      ? null
                      : const Icon(
                          Icons.person_rounded,
                          color: AppColors.surface,
                          size: 50,
                        ),
                ),
                const SizedBox(height: 16),
                // Nama pengguna
                Text(
                  _userData!['nama'] ?? 'Pengguna',
                  style: const TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w700,
                    color: AppColors.surface,
                  ),
                ),
              ],
            ),
          ),

          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Informasi akun
                  const Text(
                    'Informasi Akun',
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      color: AppColors.textPrimary,
                    ),
                  ),

                  const SizedBox(height: 12),

                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: AppColors.surface,
                      borderRadius: BorderRadius.circular(16),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.03),
                          blurRadius: 8,
                          offset: const Offset(0, 4),
                        ),
                      ],
                    ),
                    child: Column(
                      children: [
                        // Informasi email
                        _buildProfileItem(
                          icon: Icons.email_rounded,
                          title: 'Email',
                          value: _userData!['email'] ?? 'Belum ada email',
                        ),
                        const Divider(
                          color: AppColors.primaryLight,
                          height: 24,
                          thickness: 1,
                        ),
                        // Informasi tanggal bergabung
                        _buildProfileItem(
                          icon: Icons.calendar_today_rounded,
                          title: 'Bergabung Sejak',
                          value: _formatDate(_userData!['created_at']),
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(height: 24),

                  // Pengaturan akun
                  const Text(
                    'Pengaturan',
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      color: AppColors.textPrimary,
                    ),
                  ),

                  const SizedBox(height: 12),

                  // Edit profil
                  _buildActionButton(
                    icon: Icons.edit_outlined,
                    label: 'Edit Profil',
                    onTap: () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (context) => const EditProfileScreen(),
                        ),
                      );
                    },
                  ),

                  const SizedBox(height: 10),

                  // Logout
                  _buildActionButton(
                    icon: Icons.logout_rounded,
                    label: 'Keluar dari Akun',
                    // Tema bahaya
                    isDanger: true,
                    onTap: () async {
                      final navigator = Navigator.of(context);
                      // Dialog konfirmasi logout
                      final bool? confirmation = await showDialog<bool>(
                        context: context,
                        barrierDismissible: false,
                        builder: (BuildContext dialogContext) {
                          return AlertDialog(
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(16),
                            ),
                            title: const Row(
                              children: [
                                Icon(
                                  Icons.logout_rounded,
                                  color: AppColors.danger,
                                  size: 24,
                                ),
                                SizedBox(width: 10),
                                Text(
                                  'Keluar dari Akun',
                                  style: TextStyle(
                                    fontSize: 17,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ],
                            ),
                            content: const Text(
                              'Anda yakin ingin logout?\nAnda perlu login kembali untuk mengakses aplikasi.',
                              style: TextStyle(fontSize: 14),
                            ),
                            actions: [
                              TextButton(
                                onPressed: () =>
                                    Navigator.of(dialogContext).pop(false),
                                child: const Text(
                                  'Tidak',
                                  style: TextStyle(
                                    color: AppColors.textSecondary,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                              ElevatedButton(
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: AppColors.danger,
                                  foregroundColor: AppColors.surface,
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                ),
                                onPressed: () =>
                                    Navigator.of(dialogContext).pop(true),
                                child: const Text(
                                  'Ya, Keluar',
                                  style: TextStyle(fontWeight: FontWeight.w700),
                                ),
                              ),
                            ],
                          );
                        },
                      );

                      // Jika pengguna menekan tombol keluar, lakukan logout
                      if (confirmation == true && mounted) {
                        // Proses logout dari server Firestore Authentication
                        await FirebaseAuth.instance.signOut();
                        if (context.mounted) {
                          // Kembali ke halaman login
                          navigator.pushAndRemoveUntil(
                            MaterialPageRoute(
                              builder: (context) => const LoginScreen(),
                            ),
                            (route) => false,
                          );
                          showSnackbar(context, 'Logout berhasil!');
                        }
                      }
                    },
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  // Fungsi untuk membangun informasi akun (email dan tanggal bergabung)
  Widget _buildProfileItem({
    required IconData icon,
    required String title,
    required String value,
  }) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, color: AppColors.accent, size: 22),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Judul
              Text(
                title,
                style: const TextStyle(
                  fontSize: 12,
                  color: AppColors.textSecondary,
                  fontWeight: FontWeight.w500,
                ),
              ),
              const SizedBox(height: 2),
              // Konten
              Text(
                value,
                style: const TextStyle(
                  fontSize: 14,
                  color: AppColors.textPrimary,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  // Fungsi untuk membangun tombol pengaturan (edit profil dan logout)
  Widget _buildActionButton({
    required IconData icon,
    required String label,
    required VoidCallback onTap,
    bool isDanger = false,
  }) {
    // Warna konten berdasarkan tema
    final Color contentColor = isDanger
        ? AppColors.danger
        : AppColors.textPrimary;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: isDanger
                ? AppColors.danger.withValues(alpha: 0.1)
                : Colors.transparent,
          ),
        ),
        child: Row(
          children: [
            Icon(icon, color: contentColor, size: 20),
            const SizedBox(width: 14),
            // Teks
            Expanded(
              child: Text(
                label,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: contentColor,
                ),
              ),
            ),
            // Ikon panah ke kanan
            Icon(
              Icons.chevron_right_rounded,
              color: isDanger
                  ? AppColors.danger.withValues(alpha: 0.4)
                  : AppColors.textSecondary,
              size: 20,
            ),
          ],
        ),
      ),
    );
  }
}
