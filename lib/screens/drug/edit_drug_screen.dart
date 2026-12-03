import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../../core/constants/colors.dart';
import '../../core/utils/snackbar.dart';

// Widget EditDrugScreen
class EditDrugScreen extends StatefulWidget {
  // UID dokumen obat di Firestore
  final String drugId;
  // Data awal obat sebelum diedit
  final Map<String, dynamic> initialData;

  const EditDrugScreen({
    super.key,
    required this.drugId,
    required this.initialData,
  });

  @override
  State<EditDrugScreen> createState() => _EditDrugScreenState();
}

// State untuk EditDrugScreen
class _EditDrugScreenState extends State<EditDrugScreen> {
  final _formKey = GlobalKey<FormState>();

  // Variabel controller form input
  late TextEditingController _nameController;
  late TextEditingController _dosageController;
  late TextEditingController _ruleController;

  // Menyimpan byte foto baru jika ada perubahan.
  Uint8List? _selectedImage;
  // Menyimpan string foto lama dari Firestore
  String? _existingBase64Image;

  // Penggunaan image_picker untuk memilih gambar dari galeri atau kamera
  final ImagePicker _picker = ImagePicker();
  // State indikator proses loading
  bool _isLoading = false;

  @override
  void initState() {
    super.initState();
    // Inisialisasi controller dengan data awal obat
    _nameController = TextEditingController(
      text: widget.initialData['nama_obat'] ?? '',
    );
    _dosageController = TextEditingController(
      text: widget.initialData['dosis'] ?? '',
    );
    _ruleController = TextEditingController(
      text: widget.initialData['aturan_pakai'] ?? '',
    );
    _existingBase64Image = widget.initialData['resep_obat'];
  }

  @override
  void dispose() {
    // Membersihkan controller dari memori saat screen ditutup
    _nameController.dispose();
    _dosageController.dispose();
    _ruleController.dispose();
    super.dispose();
  }

  // Fungsi mengambil gambar baru dari kamera atau galeri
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

  // Fungsi untuk memproses pembaruan data obat ke Firestore
  Future<void> _updateDrug() async {
    // Validasi form input
    if (!_formKey.currentState!.validate()) return;

    // Indikator loading aktif
    setState(() {
      _isLoading = true;
    });

    try {
      String finalImageBase64 = _existingBase64Image ?? '';

      // Jika user memilih gambar baru, konversi ke Base64 string
      if (_selectedImage != null) {
        finalImageBase64 = base64Encode(_selectedImage!);
      }

      // Sanitasi input nama obat (Kapitalisasi huruf pertama)
      String nameDrugInput = _nameController.text.trim();
      if (nameDrugInput.isNotEmpty) {
        nameDrugInput =
            nameDrugInput[0].toUpperCase() + nameDrugInput.substring(1);
      }

      final String? currentUid = FirebaseAuth.instance.currentUser?.uid;

      // Ambil semua obat milik user ini untuk dicek secara lokal
      final allDrugs = await FirebaseFirestore.instance
          .collection('obat')
          .where('pengguna_id', isEqualTo: currentUid)
          .get();

      bool isDuplicate = false;
      for (var doc in allDrugs.docs) {
        final String existingName = (doc.data()['nama_obat'] ?? '')
            .toString()
            .toLowerCase();
        // Cek apakah nama sama (case-insensitive) dan bukan dokumen yang sedang diedit
        if (existingName == nameDrugInput.toLowerCase() &&
            doc.id != widget.drugId) {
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
          setState(() => _isLoading = false);
        }
        return;
      }

      // Update data obat di collection 'obat' berdasarkan drugId
      await FirebaseFirestore.instance
          .collection('obat')
          .doc(widget.drugId)
          .update({
            'nama_obat': nameDrugInput,
            'dosis': _dosageController.text.trim(),
            'aturan_pakai': _ruleController.text.trim(),
            'resep_obat': finalImageBase64,
            'updated_at': FieldValue.serverTimestamp(),
          });

      // Kirim riwayat log pembaruan ke collection 'notifikasi'
      await FirebaseFirestore.instance.collection('notifikasi').add({
        'pengguna_id': currentUid,
        'title': 'Obat Diperbarui',
        'message': 'Data obat $nameDrugInput berhasil diperbarui.',
        'type': 'system',
        'status': 'info',
        'is_read': false,
        'created_at': FieldValue.serverTimestamp(),
      });

      if (mounted) {
        // Snackbar sukses
        showSnackbar(context, 'Obat berhasil diperbarui!');
        // Kembali ke halaman sebelumnya dan kirim sinyal sukses
        Navigator.pop(context, true);
      }
    } catch (e) {
      if (mounted) {
        // Snackbar gagal
        showSnackbar(context, 'Gagal memperbarui obat: $e', isError: true);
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

  // Bangun tampilan halaman edit data obat
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.primaryLight,
      // AppBar halaman edit data obat
      appBar: AppBar(
        title: const Text(
          'Edit Obat',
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
                    // Ubah foto resep obat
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
                            : (_existingBase64Image != null &&
                                  _existingBase64Image!.isNotEmpty)
                            ? ClipRRect(
                                borderRadius: BorderRadius.circular(16),
                                child: Image.memory(
                                  base64Decode(_existingBase64Image!),
                                  fit: BoxFit.cover,
                                ),
                              )
                            : Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: const [
                                  Icon(
                                    Icons.add_photo_alternate_rounded,
                                    color: AppColors.accent,
                                    size: 40,
                                  ),
                                  SizedBox(height: 8),
                                  Text(
                                    'Ketuk untuk ubah foto resep',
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

                    // Tombol perbarui data obat
                    SizedBox(
                      width: double.infinity,
                      height: 50,
                      child: ElevatedButton(
                        onPressed: _updateDrug,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.primary,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                          elevation: 0,
                        ),
                        child: const Text(
                          'Perbarui Data Obat',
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
