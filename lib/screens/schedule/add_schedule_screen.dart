import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:intl/intl.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../core/constants/colors.dart';
import '../../core/utils/snackbar.dart';

// Widget AddScheduleScreen
class AddScheduleScreen extends StatefulWidget {
  const AddScheduleScreen({super.key});

  @override
  State<AddScheduleScreen> createState() => _AddScheduleScreenState();
}

// State untuk AddScheduleScreen
class _AddScheduleScreenState extends State<AddScheduleScreen> {
  final _formKey = GlobalKey<FormState>();

  // State untuk obat yang dipilih
  String? _selectedObatId;
  String? _selectedObatName;

  // State untuk tanggal dan jam
  DateTime? _startDate;
  DateTime? _endDate;
  TimeOfDay? _selectedTime;

  // State indikator loading
  bool _isLoading = false;
  String _loadingMessage = 'Memeriksa jadwal...';

  // Fungsi memvalidasi perulangan tanggal dan menyimpan sekumpulan jadwal ke Firestore
  Future<void> _saveSchedules() async {
    // Validasi form
    if (!_formKey.currentState!.validate() ||
        _selectedObatId == null ||
        _startDate == null ||
        _endDate == null ||
        _selectedTime == null) {
      return;
    }

    // Indikator loading aktif
    setState(() {
      _isLoading = true;
      _loadingMessage = 'Memeriksa jadwal yang sudah ada...';
    });

    try {
      final String? uid = FirebaseAuth.instance.currentUser?.uid;
      if (uid == null) {
        showSnackbar(
          context,
          'Sesi login berakhir. Silakan login kembali.',
          isError: true,
        );
        return;
      }

      final DateTime sekarangGlobal = DateTime.now();
      final String stringJamFormatted = _selectedTime!.format(context);

      final existingSchedules = await FirebaseFirestore.instance
          .collection('jadwal')
          .where('pengguna_id', isEqualTo: uid)
          .where('obat_id', isEqualTo: _selectedObatId)
          .get();

      WriteBatch batch = FirebaseFirestore.instance.batch();

      String dateKey(DateTime date) => DateFormat('yyyy-MM-dd').format(date);

      final existingScheduleKeys = existingSchedules.docs.map((doc) {
        final data = doc.data();
        final date = (data['tanggal'] as Timestamp).toDate();
        return '${dateKey(date)}|${data['jam']}';
      }).toSet();

      final startDate = DateTime(
        _startDate!.year,
        _startDate!.month,
        _startDate!.day,
      );
      final endDate = DateTime(_endDate!.year, _endDate!.month, _endDate!.day);

      DateTime currentDay = startDate;
      while (!currentDay.isAfter(endDate)) {
        final scheduleKey = '${dateKey(currentDay)}|$stringJamFormatted';
        if (existingScheduleKeys.contains(scheduleKey)) {
          if (mounted) {
            final tglFormat = DateFormat('dd MMM yyyy').format(currentDay);
            showSnackbar(
              context,
              'Jadwal $_selectedObatName pada $tglFormat jam $stringJamFormatted sudah tersedia!',
              isError: true,
            );
          }
          return;
        }
        currentDay = currentDay.add(const Duration(days: 1));
      }

      setState(() {
        _loadingMessage = 'Menyimpan jadwal ke Firebase...';
      });

      currentDay = startDate;
      while (!currentDay.isAfter(endDate)) {
        // Siapkan UID untuk dokumen jadwal
        DocumentReference jadwalRef = FirebaseFirestore.instance
            .collection('jadwal')
            .doc();

        // Gabungkan tanggal berjalan dan jam menjadi satu titik waktu spesifik (waktu_tampil)
        DateTime exactTime = DateTime(
          currentDay.year,
          currentDay.month,
          currentDay.day,
          _selectedTime!.hour,
          _selectedTime!.minute,
        );

        // Evaluasi status secara dinamis untuk setiap tanggal di dalam perulangan loop
        String statusHariIni = 'mendatang';
        if (exactTime.isBefore(sekarangGlobal)) {
          statusHariIni = 'terlewat';
        }

        // Masukkan data jadwal ke dalam Batch dengan status dinamis hasil evaluasi
        batch.set(jadwalRef, {
          'pengguna_id': uid,
          'obat_id': _selectedObatId,
          'tanggal': Timestamp.fromDate(currentDay),
          'jam': stringJamFormatted,
          'status': statusHariIni,
          'created_at': FieldValue.serverTimestamp(),
        });

        // Masukkan data notifikasi pengingat ke dalam Batch
        DocumentReference notifRef = FirebaseFirestore.instance
            .collection('notifikasi')
            .doc();
        batch.set(notifRef, {
          'pengguna_id': uid,
          'title': 'Waktunya Minum Obat! 💊',
          'message': 'Jangan lupa minum $_selectedObatName sekarang ya.',
          'type': 'reminder',
          'status': statusHariIni == 'terlewat' ? 'terlewatkan' : 'pending',
          'is_read': false,
          'created_at': FieldValue.serverTimestamp(),
          'waktu_tampil': Timestamp.fromDate(exactTime),
          'jadwal_id': jadwalRef.id,
        });

        currentDay = currentDay.add(const Duration(days: 1));
      }

      await batch.commit();

      if (!mounted) return;
      // Snackbar sukses
      showSnackbar(context, 'Jadwal berhasil disimpan!');
      // Kembali ke halaman daftar jadwal
      Navigator.pop(context);
    } catch (e) {
      if (!mounted) return;
      // Snackbar gagal
      showSnackbar(context, 'Gagal menyimpan jadwal: $e', isError: true);
    } finally {
      // Indikator loading nonaktif
      if (mounted) setState(() => _isLoading = false);
    }
  }

  // Bangun tampilan halaman tambah obat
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
        // AppBar halaman tambah obat
        backgroundColor: AppColors.primaryLight,
        appBar: AppBar(
          title: Text(
            "Tambah Jadwal",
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
            : Form(
                key: _formKey,
                child: ListView(
                  padding: const EdgeInsets.all(24),
                  children: [
                    // Pilih obat
                    _buildSectionTitle("Pilih Obat"),
                    _buildObatDropdown(),
                    const SizedBox(height: 20),

                    // Tanggal mulai dan selesai
                    _buildSectionTitle("Rentang Tanggal"),
                    _buildDatePickerTile("Tanggal Mulai", _startDate, true),
                    const SizedBox(height: 12),
                    _buildDatePickerTile("Tanggal Selesai", _endDate, false),
                    const SizedBox(height: 20),

                    // Jam penggunaan obat
                    _buildSectionTitle("Waktu Penggunaan"),
                    _buildTimePickerTile(),
                    const SizedBox(height: 36),

                    // Tombol simpan jadwal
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
                        onPressed: _saveSchedules,
                        child: Text(
                          "Simpan Jadwal",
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
          onChanged: (val) {
            setState(() {
              _selectedObatId = val;
              final selectedDoc = snapshot.data!.docs.firstWhere(
                (doc) => doc.id == val,
              );
              _selectedObatName = selectedDoc['nama_obat'];
            });
          },
        );
      },
    );
  }

  // Widget input tanggal
  Widget _buildDatePickerTile(String label, DateTime? date, bool isStart) {
    return FormField<DateTime>(
      initialValue: date,
      // Validasi input tanggal
      validator: (_) {
        if (isStart && _startDate == null) return 'Tanggal mulai wajib diisi!';
        if (!isStart && _endDate == null) return 'Tanggal selesai wajib diisi!';
        return null;
      },
      builder: (FormFieldState<DateTime> state) {
        return InkWell(
          onTap: () async {
            // Tanggal hari ini, tanggal mulai yang dipilih, dan tanggal akhir yang dipilih harus setelah hari tanggal mulai
            DateTime now = DateTime.now();
            DateTime firstDate = isStart ? now : (_startDate ?? now);
            DateTime initialDate = (date != null && date.isAfter(firstDate))
                ? date
                : firstDate;

            // Pengaturan tema dari date picker
            DateTime? picked = await showDatePicker(
              context: context,
              initialDate: initialDate,
              firstDate: firstDate,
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
                if (isStart) {
                  _startDate = picked;
                  if (_endDate != null && _endDate!.isBefore(_startDate!)) {
                    _endDate = _startDate;
                  }
                } else {
                  _endDate = picked;
                }
                state.didChange(picked);
              });
            }
          },
          // Dekorasi input tanggal dengan teks
          child: InputDecorator(
            decoration: _buildInputDecoration(label).copyWith(
              errorText: state.errorText,
              suffixIcon: const Icon(
                Icons.calendar_today_rounded,
                color: AppColors.primary,
                size: 20,
              ),
            ),
            child: Text(
              date == null ? label : DateFormat('dd MMM yyyy').format(date),
              style: GoogleFonts.poppins(
                fontSize: 14,
                color: date == null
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

  // Widget input jam
  Widget _buildTimePickerTile() {
    return FormField<TimeOfDay>(
      initialValue: _selectedTime,
      // Validasi input jam
      validator: (value) =>
          _selectedTime == null ? 'Waktu minum obat wajib diisi!' : null,
      builder: (FormFieldState<TimeOfDay> state) {
        return InkWell(
          onTap: () async {
            // Pengaturan tema dari time picker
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
              // Logika pengecekan dipindah seutuhnya ke fungsi _saveSchedules
              // untuk memproses pemisahan status secara presisi dan objektif per tanggal eksekusi.
              setState(() {
                _selectedTime = picked;
                state.didChange(picked);
              });
            }
          },
          // Dekorasi input jam dengan teks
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
