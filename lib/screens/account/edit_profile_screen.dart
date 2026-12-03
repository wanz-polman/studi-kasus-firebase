import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../../core/constants/colors.dart';
import '../../core/utils/snackbar.dart';

// Widget EditProfileScreen
class EditProfileScreen extends StatefulWidget {
  const EditProfileScreen({super.key});

  @override
  State<EditProfileScreen> createState() => _EditProfileScreenState();
}

// State untuk EditProfileScreen
class _EditProfileScreenState extends State<EditProfileScreen> {
  // Kunci global untuk validasi status field di dalam widget form
  final _formKey = GlobalKey<FormState>();

  // Pengontrol teks untuk setiap field input
  final TextEditingController _nameController = TextEditingController();
  final TextEditingController _emailController = TextEditingController();
  final TextEditingController _dateController = TextEditingController();

  // Simpan gambar yang dipilih dari galeri atau kamera
  Uint8List? _selectedImage;
  // Simpan data string gambar profil Base64
  String? _existingBase64Image;
  // Package image_picker untuk memilih gambar dari galeri atau kamera
  final ImagePicker _picker = ImagePicker();

  // Status loading dan menyimpan data
  bool _isLoading = true;
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    // Memuat data awal pengguna
    _fetchCurrentUserData();
  }

  @override
  void dispose() {
    // Bersihkan seluruh memori controller
    _nameController.dispose();
    _emailController.dispose();
    _dateController.dispose();
    super.dispose();
  }

  // Menarik data pengguna yang sedang login
  Future<void> _fetchCurrentUserData() async {
    try {
      final currentUser = FirebaseAuth.instance.currentUser;
      if (currentUser != null) {
        // Ambil dokumen pengguna berdasarkan UID pengguna
        final docSnapshot = await FirebaseFirestore.instance
            .collection('users')
            .doc(currentUser.uid)
            .get();

        if (docSnapshot.exists && docSnapshot.data() != null) {
          final data = docSnapshot.data()!;
          setState(() {
            // Masukkan data Firestore ke pengontrol field
            _nameController.text = data['nama'] ?? '';
            _emailController.text = data['email'] ?? '';
            _dateController.text = _formatDate(data['created_at']);
            _existingBase64Image = data['foto_profil'];
            // Indikator loading dinonaktifkan
            _isLoading = false;
          });
        }
      }
    } catch (e) {
      debugPrint("Error mengambil data: $e");
      setState(() => _isLoading = false);
    }
  }

  // Fungsi bantuan untuk format tanggal
  String _formatDate(dynamic dateData) {
    if (dateData == null) return '-';
    if (dateData is Timestamp) {
      DateTime dt = dateData.toDate();
      final listBulan = [
        'Januari',
        'Februari',
        'Maret',
        'April',
        'Mei',
        'Juni',
        'Juli',
        'Agustus',
        'September',
        'Oktober',
        'November',
        'Desember',
      ];
      return "${dt.day} ${listBulan[dt.month - 1]} ${dt.year}";
    }
    return dateData.toString();
  }

  // Memilih gambar dari galeri atau kamera
  Future<void> _pickImage(ImageSource source) async {
    try {
      // Buka antarmuka galeri atau kamera dengan kompresi kualitas 40%
      final XFile? pickedFile = await _picker.pickImage(
        source: source,
        imageQuality: 40,
        maxWidth: 1024,
        maxHeight: 1024,
      );

      if (pickedFile != null) {
        final imageBytes = await pickedFile.readAsBytes();
        if (!mounted) return;
        setState(() {
          _selectedImage = imageBytes;
        });
      }
    } catch (e) {
      debugPrint("Gagal mengambil gambar: $e");
    }
  }

  // Menampilkan opsi sumber gambar
  void _showImageSourceOptions() {
    showModalBottomSheet(
      context: context,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Gambar dari kamera
            ListTile(
              leading: const Icon(
                Icons.camera_alt_rounded,
                color: AppColors.primary,
              ),
              title: const Text(
                'Ambil dari Kamera',
                style: TextStyle(fontWeight: FontWeight.w600),
              ),
              onTap: () {
                Navigator.pop(context);
                _pickImage(ImageSource.camera);
              },
            ),
            // Gambar dari galeri
            ListTile(
              leading: const Icon(
                Icons.photo_library_rounded,
                color: AppColors.primary,
              ),
              title: const Text(
                'Pilih dari Galeri',
                style: TextStyle(fontWeight: FontWeight.w600),
              ),
              onTap: () {
                Navigator.pop(context);
                _pickImage(ImageSource.gallery);
              },
            ),
          ],
        ),
      ),
    );
  }

  // Menyimpan perubahan profil pengguna
  Future<void> _saveProfileChanges() async {
    // Batalkan proses jika input tidak valid
    if (!_formKey.currentState!.validate()) return;

    // Indikator penyimpanan aktif
    setState(() {
      _isSaving = true;
    });

    try {
      final currentUser = FirebaseAuth.instance.currentUser;
      if (currentUser == null) return;

      // Gunakan string gambar Base64 lama sebagai default
      String finalImageBase64 = _existingBase64Image ?? '';

      // Jika user memilih gambar baru, konversi ke Base64
      if (_selectedImage != null) {
        finalImageBase64 = base64Encode(_selectedImage!);
      }

      // Perbarui hanya pada field yang diizinkan
      await FirebaseFirestore.instance
          .collection('users')
          .doc(currentUser.uid)
          .update({
            'nama': _nameController.text.trim(),
            'foto_profil': finalImageBase64,
          });

      if (mounted) {
        // Snackbar sukses
        showSnackbar(context, 'Profil berhasil diperbarui!');
        // Kembali ke halaman sebelumnya
        Navigator.pop(context);
      }
    } catch (e) {
      if (mounted) {
        // Snackbar gagal
        showSnackbar(context, 'Gagal memperbarui profil: $e', isError: true);
      }
    } finally {
      if (mounted) {
        // Indikator penyimpanan dinonaktifkan
        setState(() {
          _isSaving = false;
        });
      }
    }
  }

  // Fungsi bantuan untuk menampilkan gambar profil sesuai prioritas
  Widget _buildProfileImage() {
    // Gambar lokal yang baru dipilih pengguna lewat picker
    if (_selectedImage != null) {
      return Image.memory(_selectedImage!, fit: BoxFit.cover);
    }
    // Gambar konversi Base64 dari Firestore
    else if (_existingBase64Image != null && _existingBase64Image!.isNotEmpty) {
      try {
        return Image.memory(
          base64Decode(_existingBase64Image!),
          fit: BoxFit.cover,
        );
      } catch (e) {
        return const Icon(Icons.person, size: 50, color: AppColors.primary);
      }
    }
    // Gambar default
    return const Icon(Icons.person, size: 50, color: AppColors.primary);
  }

  // Bangun tampilan halaman edit profil
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.primaryLight,
      appBar: AppBar(
        title: const Text(
          'Edit Profil',
          style: TextStyle(
            fontWeight: FontWeight.w700,
            fontSize: 18,
            color: AppColors.surface,
          ),
        ),
        backgroundColor: AppColors.primary,
        elevation: 0,
        iconTheme: const IconThemeData(color: AppColors.surface),
        centerTitle: true,
      ),
      body: _isLoading
          ? const Center(
              child: CircularProgressIndicator(color: AppColors.primary),
            )
          : SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: Form(
                key: _formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Center(
                      child: GestureDetector(
                        onTap: _showImageSourceOptions,
                        child: Stack(
                          alignment: Alignment.bottomRight,
                          children: [
                            // Gambar profil pengguna
                            Container(
                              width: 120,
                              height: 120,
                              decoration: BoxDecoration(
                                color: AppColors.surface,
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: AppColors.primary.withValues(
                                    alpha: 0.3,
                                  ),
                                  width: 3,
                                ),
                              ),
                              child: ClipOval(child: _buildProfileImage()),
                            ),
                            // Ikon kamera untuk memilih gambar
                            Container(
                              padding: const EdgeInsets.all(8),
                              decoration: const BoxDecoration(
                                color: AppColors.primary,
                                shape: BoxShape.circle,
                              ),
                              child: const Icon(
                                Icons.camera_alt_rounded,
                                color: AppColors.surface,
                                size: 20,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),

                    const SizedBox(height: 32),

                    // Field Nama Lengkap
                    _buildInputLabel('Nama Lengkap'),
                    TextFormField(
                      controller: _nameController,
                      style: const TextStyle(
                        fontSize: 14,
                        color: AppColors.textPrimary,
                      ),
                      decoration: _buildInputDecoration(
                        'Masukkan nama lengkap',
                      ),
                      validator: (value) =>
                          value == null || value.trim().isEmpty
                          ? 'Nama tidak boleh kosong!'
                          : null,
                    ),

                    const SizedBox(height: 20),

                    // Field Email
                    _buildInputLabel('Email (Tidak dapat diubah)'),
                    TextFormField(
                      controller: _emailController,
                      // Kolom dikunci
                      readOnly: true,
                      style: const TextStyle(
                        fontSize: 14,
                        color: AppColors.textSecondary,
                      ),
                      decoration: _buildInputDecoration(
                        '',
                      ).copyWith(fillColor: Colors.grey.withValues(alpha: 0.1)),
                    ),

                    const SizedBox(height: 20),

                    // Field Tanggal Bergabung
                    _buildInputLabel('Bergabung Sejak (Tidak dapat diubah)'),
                    TextFormField(
                      controller: _dateController,
                      // Kolom dikunci
                      readOnly: true,
                      style: const TextStyle(
                        fontSize: 14,
                        color: AppColors.textSecondary,
                      ),
                      decoration: _buildInputDecoration(
                        '',
                      ).copyWith(fillColor: Colors.grey.withValues(alpha: 0.1)),
                    ),
                    const SizedBox(height: 32),

                    // Tombol Simpan
                    SizedBox(
                      width: double.infinity,
                      height: 50,
                      child: ElevatedButton(
                        // Nonaktif tombol saat sedang menyimpan
                        onPressed: _isSaving ? null : _saveProfileChanges,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.primary,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                          elevation: 0,
                        ),
                        child: _isSaving
                            ? const SizedBox(
                                width: 24,
                                height: 24,
                                child: CircularProgressIndicator(
                                  color: AppColors.surface,
                                  strokeWidth: 2.5,
                                ),
                              )
                            : const Text(
                                'Simpan Perubahan',
                                style: TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.surface,
                                ),
                              ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
    );
  }

  // Fungsi bantuan untuk membangun label input
  Widget _buildInputLabel(String labelText) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Text(
        labelText,
        style: const TextStyle(
          fontSize: 14,
          fontWeight: FontWeight.w700,
          color: AppColors.textPrimary,
        ),
      ),
    );
  }

  // Fungsi bantuan untuk membangun InputDecoration
  InputDecoration _buildInputDecoration(String hintText) {
    return InputDecoration(
      hintText: hintText,
      hintStyle: const TextStyle(
        fontSize: 13,
        color: AppColors.textSecondary,
        fontWeight: FontWeight.w400,
      ),
      fillColor: AppColors.surface,
      filled: true,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide.none,
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide.none,
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: AppColors.primary, width: 1.5),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: AppColors.danger, width: 1.5),
      ),
    );
  }
}
