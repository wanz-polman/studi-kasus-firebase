import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../../core/constants/colors.dart';
import '../../core/utils/snackbar.dart';

// Widget AddDrugScreen
class AddDrugScreen extends StatefulWidget {
  const AddDrugScreen({super.key});

  @override
  State<AddDrugScreen> createState() => _AddDrugScreenState();
}

// State untuk AddDrugScreen
class _AddDrugScreenState extends State<AddDrugScreen> {
  final _formKey = GlobalKey<FormState>();

  // Controller untuk menangkap input teks form
  final TextEditingController _nameController = TextEditingController();
  final TextEditingController _dosageController = TextEditingController();
  final TextEditingController _ruleController = TextEditingController();

  // Menyimpan byte gambar agar dapat digunakan di web dan perangkat.
  Uint8List? _selectedImage;
  // Instance untuk memilih gambar
  final ImagePicker _picker = ImagePicker();
  // State indikator loading
  bool _isLoading = false;
  String _loadingMessage = 'Memproses...';

  @override
  void dispose() {
    // Membersihkan controller dari memori saat screen ditutup
    _nameController.dispose();
    _dosageController.dispose();
    _ruleController.dispose();
    super.dispose();
  }

  // Fungsi mengambil gambar dari Kamera atau Galeri
  Future<void> _pickImage(ImageSource source) async {
    try {
      final XFile? pickedFile = await _picker.pickImage(
        source: source,
        // Kompresi kualitas gambar (40%) untuk menghemat storage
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

  // Fungsi untuk menampilkan opsi pilihan sumber gambar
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
            // Ambil dari kamera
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
            // Pilih dari galeri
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

  // Fungsi memvalidasi, mengonversi gambar ke Base64, dan menyimpan data ke Firestore
  Future<void> _saveDrugToFirestore() async {
    // Validasi form input
    if (!_formKey.currentState!.validate()) return;

    // Indikator loading aktif
    setState(() {
      _isLoading = true;
      _loadingMessage = 'Memeriksa data obat...';
    });

    try {
      String base64Image = '';

      // Konversi file gambar ke string Base64 jika ada
      if (_selectedImage != null) {
        base64Image = base64Encode(_selectedImage!);
      }

      // Ubah kode trim() biasa menjadi pembersihan kapitalisasi
      String nameDrugInput = _nameController.text.trim();

      // Membuat huruf pertama otomatis Kapital agar serasi saat diurutkan
      if (nameDrugInput.isNotEmpty) {
        nameDrugInput =
            nameDrugInput[0].toUpperCase() + nameDrugInput.substring(1);
      }

      final String? currentUid = FirebaseAuth.instance.currentUser?.uid;

      // Ambil semua obat milik user untuk validasi lokal
      final allDrugs = await FirebaseFirestore.instance
          .collection('obat')
          .where('pengguna_id', isEqualTo: currentUid)
          .get()
          .timeout(
            const Duration(seconds: 15),
            onTimeout: () => throw TimeoutException(
              'Pemeriksaan data obat melewati batas waktu.',
            ),
          );

      // Cek duplikasi secara case-insensitive
      bool isDuplicate = false;
      for (var doc in allDrugs.docs) {
        final String existingName = (doc.data()['nama_obat'] ?? '')
            .toString()
            .toLowerCase();
        if (existingName == nameDrugInput.toLowerCase()) {
          isDuplicate = true;
          break;
        }
      }

      if (isDuplicate) {
        if (mounted) {
          showSnackbar(
            context,
            'Obat $nameDrugInput sudah ada!',
            isError: true,
          );
        }
        return;
      }

      final Map<String, dynamic> drugData = {
        'pengguna_id': currentUid,
        'nama_obat': nameDrugInput,
        'dosis': _dosageController.text.trim(),
        'aturan_pakai': _ruleController.text.trim(),
        'resep_obat': base64Image,
        'created_at': FieldValue.serverTimestamp(),
        'updated_at': FieldValue.serverTimestamp(),
      };

      // Simpan data dokumen obat ke Firestore collection 'obat'
      setState(() => _loadingMessage = 'Menyimpan obat ke Firebase...');
      await FirebaseFirestore.instance
          .collection('obat')
          .add(drugData)
          .timeout(
            const Duration(seconds: 60),
            onTimeout: () => throw TimeoutException(
              'Firebase belum mengonfirmasi penyimpanan obat dalam 60 detik.',
            ),
          );

      if (mounted) {
        // Snackbar sukses
        showSnackbar(context, 'Data obat berhasil disimpan!');
        // Kembali ke halaman daftar obat
        Navigator.pop(context);
      }
    } on TimeoutException catch (e) {
      debugPrint('Timeout menyimpan obat: $e');
      if (mounted) {
        showSnackbar(
          context,
          '$e Periksa koneksi dan Firestore, lalu cek daftar obat sebelum mencoba lagi.',
          isError: true,
        );
      }
    } catch (e, stackTrace) {
      debugPrint('Gagal menyimpan obat: $e\n$stackTrace');
      if (mounted) {
        // Snackbar gagal
        showSnackbar(context, 'Gagal menyimpan ke cloud: $e', isError: true);
      }
    } finally {
      if (mounted) {
        // Indikator loading nonaktif
        setState(() {
          _isLoading = false;
        });
      }
    }
  }

  // Bangun tampilan halaman tambah obat
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.primaryLight,
      // AppBar halaman tambah obat
      appBar: AppBar(
        title: const Text(
          'Tambah Obat Baru',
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
          // Loading spinner jika sedang memuat data
          ? Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const CircularProgressIndicator(color: AppColors.primary),
                  const SizedBox(height: 12),
                  Text(
                    _loadingMessage,
                    style: const TextStyle(color: AppColors.textSecondary),
                  ),
                ],
              ),
            )
          : SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: Form(
                key: _formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Unggah foto resep obat
                    const Text(
                      'Unggah Foto Resep Obat',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: AppColors.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 8),
                    GestureDetector(
                      onTap: _showImageSourceOptions,
                      child: Container(
                        width: double.infinity,
                        height: 160,
                        decoration: BoxDecoration(
                          color: AppColors.surface,
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(
                            color: AppColors.accent.withValues(alpha: 0.3),
                            width: 1.5,
                          ),
                        ),
                        // Render pratinjau gambar jika ada, jika tidak tampilkan placeholder upload
                        child: _selectedImage != null
                            ? ClipRRect(
                                borderRadius: BorderRadius.circular(16),
                                child: Image.memory(
                                  _selectedImage!,
                                  fit: BoxFit.cover,
                                ),
                              )
                            : const Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Icon(
                                    Icons.add_photo_alternate_rounded,
                                    color: AppColors.accent,
                                    size: 40,
                                  ),
                                  SizedBox(height: 8),
                                  Text(
                                    'Ketuk untuk unggah foto resep',
                                    style: TextStyle(
                                      fontSize: 13,
                                      color: AppColors.textSecondary,
                                      fontWeight: FontWeight.w500,
                                    ),
                                  ),
                                ],
                              ),
                      ),
                    ),
                    const SizedBox(height: 24),

                    // Field input nama obat
                    _buildInputLabel('Masukkan Nama Obat'),
                    TextFormField(
                      controller: _nameController,
                      style: const TextStyle(
                        fontSize: 14,
                        color: AppColors.textPrimary,
                      ),
                      decoration: _buildInputDecoration('Misal: Paracetamol'),
                      // Validasi input nama obat
                      validator: (value) =>
                          value == null || value.trim().isEmpty
                          ? 'Nama obat wajib diisi!'
                          : null,
                    ),
                    const SizedBox(height: 20),

                    // Field input dosis obat
                    _buildInputLabel('Masukkan Dosis Obat'),
                    TextFormField(
                      controller: _dosageController,
                      style: const TextStyle(
                        fontSize: 14,
                        color: AppColors.textPrimary,
                      ),
                      decoration: _buildInputDecoration('Misal: 500mg'),
                      // Validasi input dosis obat
                      validator: (value) =>
                          value == null || value.trim().isEmpty
                          ? 'Dosis obat wajib diisi!'
                          : null,
                    ),
                    const SizedBox(height: 20),

                    // Field input aturan pakai obat
                    _buildInputLabel('Masukkan Aturan Pakai'),
                    TextFormField(
                      controller: _ruleController,
                      style: const TextStyle(
                        fontSize: 14,
                        color: AppColors.textPrimary,
                      ),
                      decoration: _buildInputDecoration(
                        'Misal: 3 kali sehari, sesudah makan',
                      ),
                      // Validasi input aturan pakai obat
                      validator: (value) =>
                          value == null || value.trim().isEmpty
                          ? 'Aturan pakai wajib diisi!'
                          : null,
                    ),
                    const SizedBox(height: 32),

                    // Tombol Simpan Data Obat
                    SizedBox(
                      width: double.infinity,
                      height: 50,
                      child: ElevatedButton(
                        onPressed: _saveDrugToFirestore,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.primary,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                          elevation: 0,
                        ),
                        child: const Text(
                          'Simpan Data Obat',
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

  // Widget teks label input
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

  // Dekorasi input field global halaman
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
