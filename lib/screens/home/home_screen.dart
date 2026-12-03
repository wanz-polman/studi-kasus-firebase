import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:intl/intl.dart';
import '../../core/constants/colors.dart';
import '../../core/utils/snackbar.dart';
import '../notification/notification_screen.dart';
import '../auth/login_screen.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'dart:async';

// Widget HomeScreen
class HomeScreen extends StatefulWidget {
  // Pemicu navigasi eksternal ke halaman daftar obat
  final VoidCallback? onNavigateToDrugs;

  const HomeScreen({super.key, this.onNavigateToDrugs});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

// State untuk HomeScreen
class _HomeScreenState extends State<HomeScreen> {
  // Menyimpan string tanggal hari ini
  String _tanggalHariIni = '';

  //Tambahkan variabel Timer
  Timer? _timer;

  // Menambahkan fungsi initState
  @override
  void initState() {
    super.initState();
    _setTanggalHariIni();
    _setupPushNotifications();

    // Jalankan auto sweep sekali saat aplikasi pertama kali dibuka
    _runAutoSweep();

    // Tambahkan Timer yang berdetak setiap 1 minute untuk me-refresh layar
    _timer = Timer.periodic(const Duration(minutes: 1), (timer) {
      if (mounted) {
        _runAutoSweep();
        setState(() {});
      }
    });
  }

  // Tambahkan fungsi dispose agar Timer mati saat aplikasi ditutup
  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  // Fungsi untuk mendapatkan tanggal hari ini dalam format Bahasa Indonesia
  void _setTanggalHariIni() {
    final now = DateTime.now();
    final listHari = [
      'Senin',
      'Selasa',
      'Rabu',
      'Kamis',
      'Jumat',
      'Sabtu',
      'Minggu',
    ];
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

    setState(() {
      // Fungsi now.weekday dimulai dari 1 (Senin), jadi dikurangi 1 untuk index array
      String namaHari = listHari[now.weekday - 1];
      String namaBulan = listBulan[now.month - 1];
      _tanggalHariIni = '$namaHari, ${now.day} $namaBulan ${now.year}';
    });
  }

  // Fungsi untuk mengatur Notifikasi Push (FCM)
  Future<void> _setupPushNotifications() async {
    try {
      FirebaseMessaging messaging = FirebaseMessaging.instance;

      // Meminta izin kepada pengguna (Wajib untuk Android 13 ke atas)
      NotificationSettings settings = await messaging.requestPermission(
        alert: true,
        badge: true,
        sound: true,
      );

      if (settings.authorizationStatus == AuthorizationStatus.authorized) {
        debugPrint('Izin notifikasi diberikan oleh pengguna');

        // Mengambil Token unik dari HP ini
        String? token = await messaging.getToken();
        debugPrint('FCM Token HP ini: $token');

        // Menyimpan token tersebut ke tabel 'users' milik pengguna yang sedang login
        final currentUser = FirebaseAuth.instance.currentUser;
        if (currentUser != null && token != null) {
          await FirebaseFirestore.instance
              .collection('users')
              .doc(currentUser.uid)
              .update({'fcm_token': token});
        }
      } else {
        debugPrint('Izin notifikasi ditolak pengguna');
      }
    } catch (e) {
      debugPrint('Gagal setup FCM: $e');
    }
  }

  // Logika penyapu otomatis agar tidak mengganggu streambuilder
  Future<void> _runAutoSweep() async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) return;

    try {
      final now = DateTime.now();
      final todayStr = DateFormat('yyyy-MM-dd').format(now);

      // Ambil data jadwal mendatang milik user
      final snapshot = await FirebaseFirestore.instance
          .collection('jadwal')
          .where('pengguna_id', isEqualTo: uid)
          .where('status', isEqualTo: 'mendatang')
          .get();

      // Kembalikan jika data jadwal kosong
      if (snapshot.docs.isEmpty) return;

      final batch = FirebaseFirestore.instance.batch();
      bool hasUpdates = false;

      for (var doc in snapshot.docs) {
        final data = doc.data();
        final ts = data['tanggal'] as Timestamp?;
        final jam = data['jam'] ?? '';

        if (ts != null && jam.isNotEmpty) {
          final tanggalJadwal = ts.toDate();
          final dateStr = DateFormat('yyyy-MM-dd').format(tanggalJadwal);

          // Hanya sweeping yang terjadwal hari ini
          if (dateStr == todayStr) {
            final DateTime jadwalTime = _combineDateAndTime(tanggalJadwal, jam);
            final limitTerlewat = jadwalTime.add(const Duration(minutes: 5));

            // Jika waktu sekarang sudah melewati batas masa tenggang 5 menit
            if (now.isAfter(limitTerlewat)) {
              hasUpdates = true;
              // Antre update status tabel jadwal
              batch.update(doc.reference, {'status': 'terlewat'});

              // Antre update status tabel notifikasi pasangannya
              final notifSnap = await FirebaseFirestore.instance
                  .collection('notifikasi')
                  .where('pengguna_id', isEqualTo: uid)
                  .where('jadwal_id', isEqualTo: doc.id)
                  .get();

              for (var nDoc in notifSnap.docs) {
                batch.update(nDoc.reference, {'status': 'terlewatkan'});
              }
            }
          }
        }
      }

      if (hasUpdates) {
        await batch.commit();
        debugPrint("Auto-sweep berhasil memperbarui jadwal terlewat.");
      }
    } catch (e) {
      debugPrint("Gagal auto-sweep: $e");
    }
  }

  // Bangun tampilan beranda
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.primaryLight,
      body: Column(
        children: [
          Container(
            width: double.infinity,
            padding: const EdgeInsets.only(
              top: 60,
              left: 24,
              right: 24,
              bottom: 28,
            ),
            decoration: const BoxDecoration(
              color: AppColors.primary,
              borderRadius: BorderRadius.vertical(bottom: Radius.circular(24)),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // StreamBuilder untuk memantau perubahan nama pengguna secara real-time
                    StreamBuilder<DocumentSnapshot>(
                      stream: FirebaseFirestore.instance
                          .collection('users')
                          .doc(FirebaseAuth.instance.currentUser?.uid)
                          .snapshots(),
                      builder: (context, snapshot) {
                        String nama = '...';
                        if (snapshot.hasData && snapshot.data!.exists) {
                          String namaLengkap =
                              snapshot.data!.get('nama') ?? 'Pengguna';

                          // Ambil kata pertama saja
                          nama = namaLengkap.trim().split(' ')[0];
                        }
                        return Row(
                          children: [
                            // Nama pengguna
                            Text(
                              'Halo, $nama',
                              style: const TextStyle(
                                fontSize: 22,
                                fontWeight: FontWeight.w700,
                                color: AppColors.surface,
                              ),
                            ),
                            const SizedBox(width: 6),
                            // Icon
                            const Text(
                              '👋',
                              style: TextStyle(
                                fontSize: 20,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        );
                      },
                    ),
                    const SizedBox(height: 4),
                    // Tanggal hari ini
                    Text(
                      _tanggalHariIni,
                      style: TextStyle(
                        fontSize: 14,
                        color: AppColors.surface.withValues(alpha: 0.75),
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
                Row(
                  children: [
                    // StreamBuilder untuk menghitung total notifikasi yang belum dibaca
                    StreamBuilder<QuerySnapshot>(
                      stream: FirebaseFirestore.instance
                          .collection('notifikasi')
                          .where(
                            'pengguna_id',
                            isEqualTo: FirebaseAuth.instance.currentUser?.uid,
                          )
                          .where('is_read', isEqualTo: false)
                          // Hapus filter waktu_tampil dari query database ini
                          .snapshots(),
                      builder: (context, snapshot) {
                        int unreadCount = 0;

                        // Pindahkan filter waktunya ke sisi klien (lokal)
                        if (snapshot.hasData) {
                          final now = DateTime.now();
                          for (var doc in snapshot.data!.docs) {
                            final data = doc.data() as Map<String, dynamic>;
                            final ts = data['waktu_tampil'] as Timestamp?;

                            // Hitung ke dalam badge hanya jika waktunya sudah tiba atau lewat
                            if (ts != null && !ts.toDate().isAfter(now)) {
                              unreadCount++;
                            }
                          }
                        }

                        return Stack(
                          children: [
                            // Ikon notifikasi
                            IconButton(
                              icon: const Icon(
                                Icons.notifications_none_rounded,
                                color: AppColors.surface,
                                size: 28,
                              ),
                              onPressed: () {
                                Navigator.push(
                                  context,
                                  MaterialPageRoute(
                                    builder: (context) =>
                                        const NotificationScreen(),
                                  ),
                                );
                              },
                            ),
                            // Angka merah hanya muncul jika ada notifikasi belum dibaca yang waktunya sudah tiba
                            if (unreadCount > 0)
                              Positioned(
                                right: 6,
                                top: 6,
                                child: Container(
                                  padding: const EdgeInsets.all(4),
                                  decoration: const BoxDecoration(
                                    color: AppColors.danger,
                                    shape: BoxShape.circle,
                                  ),
                                  alignment: Alignment.center,
                                  constraints: const BoxConstraints(
                                    minWidth: 16,
                                    minHeight: 16,
                                  ),
                                  child: Text(
                                    unreadCount > 99
                                        ? '99+'
                                        : unreadCount.toString(),
                                    style: const TextStyle(
                                      color: AppColors.surface,
                                      fontSize: 10,
                                      fontWeight: FontWeight.bold,
                                    ),
                                    textAlign: TextAlign.center,
                                  ),
                                ),
                              ),
                          ],
                        );
                      },
                    ),
                    const SizedBox(width: 4),
                    // Ikon logout
                    IconButton(
                      icon: const Icon(
                        Icons.logout_rounded,
                        color: AppColors.surface,
                        size: 26,
                      ),
                      onPressed: () async {
                        final navigator = Navigator.of(context);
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
                          // Snackbar berhasil logout
                          showSnackbar(context, 'Logout berhasil!');
                        }
                      },
                    ),
                  ],
                ),
              ],
            ),
          ),

          // Konten beranda
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Statistik total jadwal keseluruhan dari Firestore milik pengguna
                  StreamBuilder<QuerySnapshot>(
                    stream: FirebaseFirestore.instance
                        .collection('jadwal')
                        .where(
                          'pengguna_id',
                          isEqualTo: FirebaseAuth.instance.currentUser?.uid,
                        )
                        .snapshots(),
                    builder: (context, snapshot) {
                      int terlewat = 0;
                      int selesai = 0;
                      int mendatang = 0;

                      if (snapshot.hasData) {
                        final now = DateTime.now();
                        DateFormat('yyyy-MM-dd').format(now);

                        for (var doc in snapshot.data!.docs) {
                          final data = doc.data() as Map<String, dynamic>;
                          final ts = data['tanggal'] as Timestamp?;

                          if (ts != null) {
                            final tanggalJadwal = ts.toDate();
                            DateFormat('yyyy-MM-dd').format(tanggalJadwal);
                            String status = data['status'] ?? 'mendatang';
                            final jam = data['jam'] ?? '';

                            // Cek kondisi terlewat secara lokal real-time untuk akurasi data
                            if (status == 'mendatang' && jam.isNotEmpty) {
                              final DateTime jadwalTime = _combineDateAndTime(
                                tanggalJadwal,
                                jam,
                              );
                              final limitTerlewat = jadwalTime.add(
                                const Duration(minutes: 5),
                              );

                              if (now.isAfter(limitTerlewat)) {
                                status = 'terlewat';
                              }
                            }

                            // Kalkulasi total keseluruhan tanpa filter hari ini
                            if (status == 'selesai') {
                              selesai++;
                            } else if (status == 'terlewat') {
                              terlewat++;
                            } else if (status == 'mendatang') {
                              mendatang++;
                            }
                          }
                        }
                      }

                      // Tiga kartu statistik dalam satu baris
                      return Row(
                        children: [
                          Expanded(
                            child: _buildStatCard(
                              terlewat.toString(),
                              'Jadwal\nTerlewat',
                              AppColors.danger,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: _buildStatCard(
                              selesai.toString(),
                              'Sudah\nDiminum',
                              AppColors.success,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: _buildStatCard(
                              mendatang.toString(),
                              'Jadwal\nMendatang',
                              AppColors.info,
                            ),
                          ),
                        ],
                      );
                    },
                  ),
                  const SizedBox(height: 24),

                  const Text(
                    'Pengingat terdekat hari ini',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                      color: AppColors.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 12),

                  // Pengingat terdekat hari ini
                  StreamBuilder<QuerySnapshot>(
                    // Ambil data jadwal
                    stream: FirebaseFirestore.instance
                        .collection('jadwal')
                        .where(
                          'pengguna_id',
                          isEqualTo: FirebaseAuth.instance.currentUser?.uid,
                        )
                        .snapshots(),
                    builder: (context, snapshot) {
                      // Jika sedang memuat, tampilkan loading
                      if (snapshot.connectionState == ConnectionState.waiting) {
                        return const Center(child: CircularProgressIndicator());
                      }

                      final placeholder = Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: AppColors.surface,
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: AppColors.primaryLight),
                        ),
                        child: const Center(
                          child: Text(
                            'Tidak ada jadwal mendatang!',
                            style: TextStyle(color: AppColors.textSecondary),
                          ),
                        ),
                      );

                      if (!snapshot.hasData || snapshot.data!.docs.isEmpty) {
                        return placeholder;
                      }

                      // Tanggal hari ini
                      final now = DateTime.now();
                      final List<Map<String, dynamic>> calon = [];

                      // Perulangan dokumen jadwal
                      for (var doc in snapshot.data!.docs) {
                        final data = doc.data() as Map<String, dynamic>;
                        final ts = data['tanggal'] as Timestamp?;
                        if (ts == null) continue;

                        final String status = data['status'] ?? 'mendatang';

                        // Jadwal yang sudah selesai tidak perlu ditampilkan
                        if (status == 'selesai') continue;

                        final jam = data['jam'] ?? '';
                        final tanggalJadwal = ts.toDate();
                        final jadwalTime = _combineDateAndTime(
                          tanggalJadwal,
                          jam,
                        );

                        // Sembunyikan dari pengingat terdekat hanya jika sudah melewati masa tenggang 5 menit
                        final limitTerlewat = jadwalTime.add(
                          const Duration(minutes: 5),
                        );
                        if (now.isAfter(limitTerlewat)) continue;

                        // Cek apakah tanggalnya sama dengan hari ini
                        final bool isHariIni =
                            tanggalJadwal.year == now.year &&
                            tanggalJadwal.month == now.month &&
                            tanggalJadwal.day == now.day;

                        // Jika bukan hari ini, langsung skip
                        if (!isHariIni) continue;

                        // Jika lolos semua filter di atas, baru masukkan sebagai calon tampil
                        calon.add({
                          'obat_id': data['obat_id'],
                          'jam': jam,
                          'waktu': jadwalTime,
                          'tanggal': tanggalJadwal,
                        });
                      }

                      if (calon.isEmpty) {
                        return placeholder;
                      }

                      // Mengambil nama obat dari referensi ID obat dan merendernya
                      return FutureBuilder<List<Map<String, dynamic>>>(
                        future: _getNearestSchedule(calon),
                        builder: (context, snap) {
                          if (!snap.hasData) {
                            return const Center(
                              child: CircularProgressIndicator(),
                            );
                          }

                          final items = snap.data!;
                          if (items.isEmpty) {
                            return placeholder;
                          }

                          return Column(
                            children: items.asMap().entries.map((entry) {
                              final isLast = entry.key == items.length - 1;
                              return Padding(
                                padding: EdgeInsets.only(
                                  bottom: isLast ? 0 : 12,
                                ),
                                child: _buildReminderCard(
                                  entry.value['namaObat'],
                                  entry.value['jam'],
                                  entry.value['waktu'],
                                ),
                              );
                            }).toList(),
                          );
                        },
                      );
                    },
                  ),
                  const SizedBox(height: 24),

                  // Daftar obat maksimal tiga obat
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text(
                        'Daftar obat',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                          color: AppColors.textPrimary,
                        ),
                      ),
                      TextButton(
                        onPressed: widget.onNavigateToDrugs,
                        child: const Text(
                          'Lihat semua',
                          style: TextStyle(
                            color: AppColors.accent,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),

                  // Ambil daftar obat dari Firestore
                  StreamBuilder<QuerySnapshot>(
                    stream: FirebaseFirestore.instance
                        .collection('obat')
                        .where(
                          'pengguna_id',
                          isEqualTo: FirebaseAuth.instance.currentUser?.uid,
                        )
                        .orderBy('nama_obat')
                        .limit(3)
                        .snapshots(),
                    builder: (context, snapshot) {
                      // Jika sedang memuat, tampilkan loading
                      if (snapshot.connectionState == ConnectionState.waiting) {
                        return const Center(child: CircularProgressIndicator());
                      }
                      // Jika tidak ada data, tampilkan pesan
                      if (!snapshot.hasData || snapshot.data!.docs.isEmpty) {
                        return Center(
                          child: Container(
                            padding: const EdgeInsets.all(16),
                            decoration: BoxDecoration(
                              color: AppColors.surface,
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(color: AppColors.primaryLight),
                            ),
                            child: const Center(
                              child: Text(
                                'Belum ada obat yang tersedia!',
                                style: TextStyle(
                                  color: AppColors.textSecondary,
                                ),
                              ),
                            ),
                          ),
                        );
                      }

                      // Jika ada data, tampilkan data
                      final docs = snapshot.data!.docs;
                      return Column(
                        children: docs.asMap().entries.map((entry) {
                          final isLast = entry.key == docs.length - 1;
                          final data =
                              entry.value.data() as Map<String, dynamic>;
                          return _buildDrugCard(
                            name: data['nama_obat'] ?? 'Tanpa Nama',
                            description:
                                '${data['dosis'] ?? ''} - ${data['aturan_pakai'] ?? ''}',
                            isLast: isLast,
                          );
                        }).toList(),
                      );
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

  // Fungsi menggabungkan objek DateTime tanggal dengan string waktu
  DateTime _combineDateAndTime(DateTime date, String jam) {
    int hour = 0;
    int minute = 0;

    try {
      String cleaned = jam.trim().toUpperCase();
      final bool isPM = cleaned.contains('PM');
      final bool isAM = cleaned.contains('AM');
      cleaned = cleaned.replaceAll('AM', '').replaceAll('PM', '').trim();

      final parts = cleaned.split(':');
      hour = int.tryParse(parts[0].trim()) ?? 0;
      if (parts.length > 1) {
        minute = int.tryParse(parts[1].trim()) ?? 0;
      }

      if (isPM && hour < 12) hour += 12;
      if (isAM && hour == 12) hour = 0;
    } catch (_) {}

    return DateTime(date.year, date.month, date.day, hour, minute);
  }

  // Fungsi mengambil data nama obat dari Firestore berdasarkan obat_id lalu mengurutkannya
  Future<List<Map<String, dynamic>>> _getNearestSchedule(
    List<Map<String, dynamic>> calon,
  ) async {
    final List<Map<String, dynamic>> hasil = [];

    for (var item in calon) {
      // Mengambil nama obat dari referensi ID obat
      String namaObat = 'Obat';
      final obatId = item['obat_id'];

      if (obatId != null && obatId.toString().isNotEmpty) {
        final obatDoc = await FirebaseFirestore.instance
            .collection('obat')
            .doc(obatId.toString())
            .get();
        if (obatDoc.exists) {
          namaObat = obatDoc['nama_obat'] ?? 'Obat';
        }
      }

      // Tambahkan ke hasil jika nama obat tidak kosong
      hasil.add({
        'namaObat': namaObat,
        'jam': item['jam'],
        'waktu': item['waktu'],
        'tanggal': item['tanggal'],
      });
    }

    // Urutkan berdasarkan waktu terdekat
    hasil.sort((a, b) {
      final DateTime waktuA = a['waktu'];
      final DateTime waktuB = b['waktu'];
      return waktuA.compareTo(waktuB);
    });

    // Tampilkan dua jadwal terdekat
    return hasil.take(2).toList();
  }

  // Komponen kartu pengingat informasi jadwal terdekat
  Widget _buildReminderCard(String namaObat, String jam, DateTime waktuJadwal) {
    // Format tanggal
    final dateFormat = DateFormat('dd MMM yyyy');
    final today = DateTime.now();
    final tanggal = DateTime(
      waktuJadwal.year,
      waktuJadwal.month,
      waktuJadwal.day,
    );
    final tomorrow = DateTime(
      today.year,
      today.month,
      today.day,
    ).add(const Duration(days: 1));

    // Konversi tanggal menjadi teks
    String displayDate;
    if (dateFormat.format(tanggal) == dateFormat.format(today)) {
      displayDate = 'Hari ini';
    } else if (dateFormat.format(tanggal) == dateFormat.format(tomorrow)) {
      displayDate = 'Besok';
    } else {
      displayDate = dateFormat.format(tanggal);
    }

    // Cek apakah sedang dalam masa tunggu (sudah lewat jamnya tapi belum 5 menit)
    final bool isWaiting =
        today.isAfter(waktuJadwal) &&
        today.isBefore(waktuJadwal.add(const Duration(minutes: 5)));

    final String statusLabel = isWaiting
        ? 'Menunggu Tindakan'
        : 'Jadwal Mendatang';
    final Color cardColor = isWaiting ? AppColors.warning : AppColors.accent;
    final IconData iconData = isWaiting
        ? Icons.notification_important_rounded
        : Icons.access_time_filled_rounded;

    // Tampilkan kartu pengingat jadwal terdekat
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: cardColor,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: AppColors.surface.withValues(alpha: 0.2),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(iconData, color: AppColors.surface, size: 24),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Nama obat
                Text(
                  namaObat,
                  style: const TextStyle(
                    color: AppColors.surface,
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 4),
                // Tanggal jadwal
                Text(
                  '$displayDate - $statusLabel',
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.75),
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              // Jam jadwal
              Text(
                jam,
                style: const TextStyle(
                  color: AppColors.surface,
                  fontSize: 14,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  // Bangun kartu komponen visual counter ringkasan statistik beranda
  Widget _buildStatCard(String count, String label, Color countColor) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 8),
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
          Text(
            count,
            style: TextStyle(
              fontSize: 26,
              fontWeight: FontWeight.w700,
              color: countColor,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            label,
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 12,
              color: AppColors.textSecondary,
              height: 1.2,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }

  // Bangun kartu pratinjau ringkas obat tunggal
  Widget _buildDrugCard({
    required String name,
    required String description,
    bool isLast = false,
  }) {
    return Container(
      margin: EdgeInsets.only(bottom: isLast ? 0 : 12),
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
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: AppColors.primaryLight,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(
                  Icons.medication_rounded,
                  color: AppColors.accent,
                  size: 24,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      name,
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                        color: AppColors.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      description,
                      style: const TextStyle(
                        fontSize: 13,
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
