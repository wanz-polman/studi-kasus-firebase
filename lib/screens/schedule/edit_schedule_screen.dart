import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:intl/intl.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../core/constants/colors.dart';
import '../../core/utils/snackbar.dart';

// Widget EditScheduleScreen
class EditScheduleScreen extends StatefulWidget {
  final String scheduleId;
  final Map<String, dynamic> initialData;

  const EditScheduleScreen({
    super.key,
    required this.scheduleId,
    required this.initialData,
  });

  @override
  State<EditScheduleScreen> createState() => _EditScheduleScreenState();
}

// State untuk EditScheduleScreen
class _EditScheduleScreenState extends State<EditScheduleScreen> {
  final _formKey = GlobalKey<FormState>();

  // State data jadwal yang diedit
  String? _selectedObatId;
  DateTime? _scheduleDate;
  TimeOfDay? _selectedTime;
  String _selectedStatus = 'mendatang';

  // State indikator loading
  bool _isLoading = false;

  @override
  void initState() {
    super.initState();
    // Mengambil data awal dari parameter halaman
    _selectedObatId = widget.initialData['obat_id'];
    _selectedStatus = widget.initialData['status'] ?? 'mendatang';

    // Parsing data tanggal ke format DateTime
    final Timestamp? ts = widget.initialData['tanggal'] as Timestamp?;
    if (ts != null) {
      _scheduleDate = ts.toDate();
    }

    // Parsing data jam dari string ke format TimeOfDay
    final String? timeStr = widget.initialData['jam'];
    if (timeStr != null && timeStr.contains(':')) {
      final parts = timeStr.split(':');
      if (parts.length == 2) {
        _selectedTime = TimeOfDay(
          hour: int.tryParse(parts[0]) ?? 0,
          minute: int.tryParse(parts[1]) ?? 0,
        );
      }
    }
  }

  // Fungsi pembantu untuk memeriksa apakah kombinasi tanggal dan jam yang dipilih sudah terlewat
  bool _isWaktuTerlewat(DateTime? tanggal, TimeOfDay? jam) {
    if (tanggal == null || jam == null) return false;

    final DateTime sekarang = DateTime.now();
    final DateTime waktuJadwal = DateTime(
      tanggal.year,
      tanggal.month,
      tanggal.day,
      jam.hour,
      jam.minute,
    );

    return waktuJadwal.isBefore(sekarang);
  }

  // Fungsi otomatisasi pembaruan status berdasarkan pilihan waktu
  void _checkAndUpdateStatus() {
    setState(() {
      final bool terlewat = _isWaktuTerlewat(_scheduleDate, _selectedTime);

      if (terlewat) {
        // Jika waktu diubah ke masa lalu, status 'mendatang' atau 'selesai' otomatis turun ke 'terlewat'
        if (_selectedStatus == 'mendatang' || _selectedStatus == 'selesai') {
          _selectedStatus = 'terlewat';
        }
      } else {
        // Jika waktu diubah ke masa depan, status 'terlewat' atau 'selesai' otomatis kembali ke 'mendatang'
        if (_selectedStatus == 'terlewat' || _selectedStatus == 'selesai') {
          _selectedStatus = 'mendatang';
        }
      }
    });
  }

  // Fungsi memperbarui satu dokumen jadwal di Firestore
  Future<void> _updateSchedule() async {
    // Validasi form
    if (!_formKey.currentState!.validate() ||
        _selectedObatId == null ||
        _scheduleDate == null ||
        _selectedTime == null) {
      return;
    }

    // Indikator loading aktif
    setState(() => _isLoading = true);

    try {
      final String uid = FirebaseAuth.instance.currentUser!.uid;

      // Ambil format string jam di awal
      final String stringJamFormatted = _selectedTime!.format(context);

      // Cek apakah terdapat jadwal lain dengan obat, tanggal, dan jam yang sama (data ganda)
      final duplicateCheck = await FirebaseFirestore.instance
          .collection('jadwal')
          .where('pengguna_id', isEqualTo: uid)
          .where('obat_id', isEqualTo: _selectedObatId)
          .where('tanggal', isEqualTo: Timestamp.fromDate(_scheduleDate!))
          .where('jam', isEqualTo: stringJamFormatted)
          .get();

      bool isDuplicate = false;
      for (var doc in duplicateCheck.docs) {
        // Pastikan dokumen yang ditemukan bukan dokumen yang sedang diedit saat ini
        if (doc.id != widget.scheduleId) {
          isDuplicate = true;
          break;
        }
      }

      if (isDuplicate) {
        if (mounted) {
          showSnackbar(
            context,
            'Jadwal dengan obat, tanggal, dan jam tersebut sudah ada!',
            isError: true,
          );
          setState(() => _isLoading = false);
        }
        return;
      }

      // 1. Update data pada koleksi jadwal berdasarkan scheduleId
      await FirebaseFirestore.instance
          .collection('jadwal')
          .doc(widget.scheduleId)
          .update({
        'obat_id': _selectedObatId,
        'tanggal': Timestamp.fromDate(_scheduleDate!),
        'jam': stringJamFormatted,
        'status': _selectedStatus,
        'updated_at': FieldValue.serverTimestamp(),
      });

      // 2. SINKRONISASI NOTIFIKASI: Cari "Pesan dari Masa Depan" dan perbarui waktunya!
      DateTime exactTime = DateTime(
        _scheduleDate!.year,
        _scheduleDate!.month,
        _scheduleDate!.day,
        _selectedTime!.hour,
        _selectedTime!.minute,
      );

      // Sesuaikan nama status khusus untuk tabel notifikasi (terlewat -> terlewatkan)
      String statusNotif = _selectedStatus == 'terlewat' ? 'terlewatkan' : _selectedStatus;

      final notifSnapshot = await FirebaseFirestore.instance
          .collection('notifikasi')
          .where('pengguna_id', isEqualTo: uid)
          .where('jadwal_id', isEqualTo: widget.scheduleId)
          .get();

      for (var doc in notifSnapshot.docs) {
        await doc.reference.update({
          'waktu_tampil': Timestamp.fromDate(exactTime),
          'status': statusNotif,
          // Opsional: Perbarui pesannya jaga-jaga kalau nama obatnya juga ikut diedit
          'message': 'Jangan lupa minum obat Anda sekarang ya.',
        });
      }

      if (!mounted) return;
      // Snackbar sukses
      showSnackbar(context, 'Jadwal berhasil diperbarui!');
      // Kembali ke halaman sebelumnya
      Navigator.pop(context);
    } catch (e) {
      if (!mounted) return;
      // Snackbar gagal
      showSnackbar(context, 'Gagal memperbarui jadwal: $e', isError: true);
    } finally {
      // Indikator loading nonaktif
      if (mounted) setState(() => _isLoading = false);
    }
  }

  // Bangun tampilan halaman edit obat
  @override
  Widget build(BuildContext context) {
    return Theme(
      data: Theme.of(context).copyWith(
        textTheme: GoogleFonts.poppinsTextTheme(Theme.of(context).textTheme),
        primaryTextTheme: GoogleFonts.poppinsTextTheme(
          Theme.of(context).primaryTextTheme,
        ),
      ),
      child: Scaffold(
        // AppBar halaman edit obat
        backgroundColor: AppColors.primaryLight,
        appBar: AppBar(
          title: Text(
            "Edit Jadwal",
            style: GoogleFonts.poppins(
              fontWeight: FontWeight.w600,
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
            : Form(
                key: _formKey,
                child: ListView(
                  padding: const EdgeInsets.all(24),
                  children: [
                    // Pilih obat
                    _buildSectionTitle("Pilih Obat"),
                    _buildObatDropdown(),
                    const SizedBox(height: 20),

                    // Tanggal jadwal harian
                    _buildSectionTitle("Tanggal Jadwal"),
                    _buildDatePickerTile(),
                    const SizedBox(height: 20),

                    // Jam penggunaan obat
                    _buildSectionTitle("Waktu Minum"),
                    _buildTimePickerTile(),
                    const SizedBox(height: 20),

                    // Status keaktifan atau pemenuhan jadwal
                    _buildSectionTitle("Status Jadwal"),
                    _buildStatusDropdown(),
                    const SizedBox(height: 36),

                    // Tombol simpan perubahan jadwal
                    SizedBox(
                      width: double.infinity,
                      height: 50,
                      child: ElevatedButton(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.primary,
                          foregroundColor: AppColors.surface,
                          elevation: 0,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        onPressed: _updateSchedule,
                        child: Text(
                          "Perbarui Jadwal",
                          style: GoogleFonts.poppins(
                            fontSize: 16,
                            fontWeight: FontWeight.w600,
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
  Widget _buildSectionTitle(String title) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Text(
        title,
        style: GoogleFonts.poppins(
          fontSize: 14,
          fontWeight: FontWeight.w600,
          color: AppColors.textPrimary,
        ),
      ),
    );
  }

  // Widget dropdown obat
  Widget _buildObatDropdown() {
    return StreamBuilder<QuerySnapshot>(
      // Ambil data obat berdasarkan pengguna yang sedang login
      stream: FirebaseFirestore.instance
          .collection('obat')
          .where(
            'pengguna_id',
            isEqualTo: FirebaseAuth.instance.currentUser?.uid,
          )
          .snapshots(),
      builder: (context, snapshot) {
        if (!snapshot.hasData) {
          return const LinearProgressIndicator(color: AppColors.primary);
        }
        return DropdownButtonFormField<String>(
          initialValue: _selectedObatId,
          style: GoogleFonts.poppins(
            fontSize: 14,
            color: AppColors.textPrimary,
            fontWeight: FontWeight.w400,
          ),
          decoration: _buildInputDecoration("Pilih obat yang tersedia"),
          icon: const Icon(
            Icons.arrow_drop_down_rounded,
            color: AppColors.primary,
            size: 28,
          ),
          dropdownColor: AppColors.surface,
          items: snapshot.data!.docs
              .map(
                (doc) => DropdownMenuItem(
                  value: doc.id,
                  child: Text(
                    doc['nama_obat'],
                    style: GoogleFonts.poppins(
                      color: AppColors.textPrimary,
                      fontWeight: FontWeight.w400,
                    ),
                  ),
                ),
              )
              .toList(),
          // Validasi input obat
          validator: (value) => value == null ? 'Obat wajib dipilih!' : null,
          onChanged: (val) => setState(() => _selectedObatId = val),
        );
      },
    );
  }

  // Widget dropdown status jadwal
  Widget _buildStatusDropdown() {
    // Cek apakah waktu saat ini mendeteksi status terlewat
    final bool terlewat = _isWaktuTerlewat(_scheduleDate, _selectedTime);

    // Sinkronisasi nilai dropdown sebelum render items
    String currentDropdownValue = _selectedStatus;
    if (terlewat &&
        (currentDropdownValue == 'mendatang' ||
            currentDropdownValue == 'selesai')) {
      currentDropdownValue = 'terlewat';
    } else if (!terlewat &&
        (currentDropdownValue == 'terlewat' ||
            currentDropdownValue == 'selesai')) {
      currentDropdownValue = 'mendatang';
    }

    return DropdownButtonFormField<String>(
      initialValue: currentDropdownValue,
      style: GoogleFonts.poppins(
        fontSize: 14,
        color: AppColors.textPrimary,
        fontWeight: FontWeight.w400,
      ),
      decoration: _buildInputDecoration("Pilih Status"),
      icon: const Icon(
        Icons.arrow_drop_down_rounded,
        color: AppColors.primary,
        size: 28,
      ),
      dropdownColor: AppColors.surface,
      // Opsi 'mendatang' hanya muncul jika waktu belum terlewat
      items: [
        if (!terlewat)
          DropdownMenuItem(
            value: 'mendatang',
            child: Text('Mendatang', style: GoogleFonts.poppins()),
          ),
        DropdownMenuItem(
          value: 'selesai',
          child: Text('Selesai', style: GoogleFonts.poppins()),
        ),
        DropdownMenuItem(
          value: 'terlewat',
          child: Text('Terlewat', style: GoogleFonts.poppins()),
        ),
      ],
      onChanged: (val) {
        if (val != null) {
          setState(() => _selectedStatus = val);
        }
      },
    );
  }

  // Widget input tanggal jadwal
  Widget _buildDatePickerTile() {
    return FormField<DateTime>(
      initialValue: _scheduleDate,
      // Validasi input tanggal
      validator: (_) => _scheduleDate == null ? 'Tanggal wajib diisi!' : null,
      builder: (FormFieldState<DateTime> state) {
        return InkWell(
          onTap: () async {
            // Tampilkan date picker bawaan flutter
            DateTime? picked = await showDatePicker(
              context: context,
              initialDate: _scheduleDate ?? DateTime.now(),
              firstDate: DateTime(2000),
              lastDate: DateTime(2100),
              builder: (pickerContext, child) {
                return Theme(
                  data: Theme.of(context).copyWith(
                    textTheme: GoogleFonts.poppinsTextTheme(
                      Theme.of(context).textTheme,
                    ),
                    colorScheme: const ColorScheme.light(
                      primary: AppColors.primary,
                      onPrimary: AppColors.surface,
                      onSurface: AppColors.textPrimary,
                    ),
                  ),
                  child: child!,
                );
              },
            );

            if (picked != null) {
              setState(() {
                _scheduleDate = picked;
                state.didChange(picked);
              });
              // Jalankan pengecekan status otomatis setelah mengganti tanggal
              _checkAndUpdateStatus();
            }
          },
          // Dekorasi input tanggal dengan teks penanda
          child: InputDecorator(
            decoration: _buildInputDecoration("Pilih Tanggal").copyWith(
              errorText: state.errorText,
              suffixIcon: const Icon(
                Icons.calendar_today_rounded,
                color: AppColors.primary,
                size: 20,
              ),
            ),
            child: Text(
              _scheduleDate == null
                  ? "Pilih Tanggal"
                  : DateFormat('dd MMM yyyy').format(_scheduleDate!),
              style: GoogleFonts.poppins(
                fontSize: 14,
                color: _scheduleDate == null
                    ? AppColors.textSecondary
                    : AppColors.textPrimary,
                fontWeight: FontWeight.w400,
              ),
            ),
          ),
        );
      },
    );
  }

  // Widget input jam jadwal
  Widget _buildTimePickerTile() {
    return FormField<TimeOfDay>(
      initialValue: _selectedTime,
      // Validasi input jam
      validator: (value) =>
          _selectedTime == null ? 'Waktu minum obat wajib diisi!' : null,
      builder: (FormFieldState<TimeOfDay> state) {
        return InkWell(
          onTap: () async {
            // Tampilkan time picker bawaan flutter
            TimeOfDay? picked = await showTimePicker(
              context: context,
              initialTime: _selectedTime ?? TimeOfDay.now(),
              builder: (pickerContext, child) {
                return Theme(
                  data: Theme.of(context).copyWith(
                    textTheme: GoogleFonts.poppinsTextTheme(
                      Theme.of(context).textTheme,
                    ),
                    colorScheme: const ColorScheme.light(
                      primary: AppColors.primary,
                      onPrimary: AppColors.surface,
                      onSurface: AppColors.textPrimary,
                    ),
                  ),
                  child: child!,
                );
              },
            );

            if (picked != null) {
              setState(() {
                _selectedTime = picked;
                state.didChange(picked);
              });
              // Jalankan pengecekan status otomatis setelah mengganti jam
              _checkAndUpdateStatus();
            }
          },
          // Dekorasi input jam dengan teks penanda
          child: InputDecorator(
            decoration: _buildInputDecoration("Pilih Jam").copyWith(
              errorText: state.errorText,
              suffixIcon: const Icon(
                Icons.access_time_rounded,
                color: AppColors.primary,
                size: 20,
              ),
            ),
            child: Text(
              _selectedTime == null
                  ? "Pilih Jam"
                  : _selectedTime!.format(context),
              style: GoogleFonts.poppins(
                fontSize: 14,
                color: _selectedTime == null
                    ? AppColors.textSecondary
                    : AppColors.textPrimary,
                fontWeight: FontWeight.w400,
              ),
            ),
          ),
        );
      },
    );
  }

  // Dekorasi input field global halaman
  InputDecoration _buildInputDecoration(String hintText) {
    return InputDecoration(
      hintText: hintText,
      hintStyle: GoogleFonts.poppins(
        fontSize: 13,
        color: AppColors.textSecondary,
        fontWeight: FontWeight.w400,
      ),
      fillColor: AppColors.surface,
      filled: true,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      errorStyle: GoogleFonts.poppins(
        fontSize: 12,
        fontWeight: FontWeight.w400,
        color: AppColors.danger,
      ),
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
      focusedErrorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: AppColors.danger, width: 1.5),
      ),
    );
  }
}
