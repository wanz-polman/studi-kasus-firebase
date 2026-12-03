import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:intl/intl.dart';
import '../../core/constants/colors.dart';

// Widget NotificationScreen
class NotificationScreen extends StatefulWidget {
  const NotificationScreen({super.key});

  @override
  State<NotificationScreen> createState() => _NotificationScreenState();
}

// State untuk NotificationScreen
class _NotificationScreenState extends State<NotificationScreen> {
  // Mengambil UID Pengguna yang sedang login
  final String? _currentUserId = FirebaseAuth.instance.currentUser?.uid;

  // Fungsi initState
  @override
  void initState() {
    super.initState();
    _markAllAsRead();
  }

  // Fungsi untuk mengubah semua is_read menjadi true (Versi Filter Lokal)
  Future<void> _markAllAsRead() async {
    if (_currentUserId == null) return;

    try {
      // 1. Ambil semua notifikasi user yang belum dibaca (Firestore dukung ini tanpa perlu index baru)
      final querySnapshot = await FirebaseFirestore.instance
          .collection('notifikasi')
          .where('pengguna_id', isEqualTo: _currentUserId)
          .where('is_read', isEqualTo: false)
          .get();

      final batch = FirebaseFirestore.instance.batch();
      final now = DateTime.now();
      bool adaDataYangDiupdate = false;

      // 2. Filter menggunakan memori lokal HP
      for (var doc in querySnapshot.docs) {
        final data = doc.data();
        final ts = data['waktu_tampil'] as Timestamp?;

        // Hanya tandai "sudah dibaca" jika jam tayangnya sudah lewat atau sama dengan sekarang
        if (ts != null && !ts.toDate().isAfter(now)) {
          batch.update(doc.reference, {'is_read': true});
          adaDataYangDiupdate = true;
        }
      }

      // 3. Eksekusi perubahan ke Firestore jika ada data yang cocok
      if (adaDataYangDiupdate) {
        await batch.commit();
        debugPrint("Berhasil menandai semua notifikasi aktif sebagai 'sudah dibaca'");
      }
    } catch (e) {
      debugPrint("Gagal update status baca: $e");
    }
  }

  // Fungsi untuk otomatis mengubah status jadi terlewatkan di database
  Future<void> _autoMarkAsMissed(String docId, String? jadwalId) async {
    try {
      final batch = FirebaseFirestore.instance.batch();

      // Ubah di koleksi notifikasi
      final notifRef = FirebaseFirestore.instance
          .collection('notifikasi')
          .doc(docId);
      batch.update(notifRef, {'status': 'terlewatkan'});

      // Ubah di koleksi jadwal
      if (jadwalId != null) {
        final jadwalRef = FirebaseFirestore.instance
            .collection('jadwal')
            .doc(jadwalId);
        batch.update(jadwalRef, {'status': 'terlewat'});
      }

      await batch.commit();
    } catch (e) {
      debugPrint("Gagal auto-update terlewatkan: $e");
    }
  }

  // Fungsi untuk mengubah format waktu Firebase (Timestamp) menjadi jam "HH:mm"
  String _formatTime(dynamic createdAt) {
    if (createdAt == null || createdAt is! Timestamp) return '--:--';
    return DateFormat('HH:mm').format(createdAt.toDate());
  }

  // Bangun tampilan halaman notifikasi
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.primaryLight,
      appBar: AppBar(
        title: const Text(
          'Notifikasi',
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
      // Pengecekan apakah user valid
      body: _currentUserId == null
          ? const Center(
              child: Text(
                'Sesi login tidak valid.',
                style: TextStyle(color: AppColors.textSecondary),
              ),
            )
          : StreamBuilder<QuerySnapshot>(
              stream: FirebaseFirestore.instance
                  .collection('notifikasi')
                  .where('pengguna_id', isEqualTo: _currentUserId)
                  // Tambahkan filter ini agar hanya muncul saat waktunya tiba/lewat
                  .where('waktu_tampil', isLessThanOrEqualTo: Timestamp.now())
                  // Ubah orderBy menjadi waktu_tampil
                  .orderBy('waktu_tampil', descending: true)
                  .snapshots(),
              builder: (context, snapshot) {
                // Menampilkan loading saat mengambil data
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return const Center(
                    child: CircularProgressIndicator(color: AppColors.primary),
                  );
                }

                // Menampilkan pesan error jika terjadi kegagalan
                if (snapshot.hasError) {
                  return Center(
                    child: Text('Terjadi kesalahan: ${snapshot.error}'),
                  );
                }

                // Menampilkan pesan jika notifikasi kosong
                if (!snapshot.hasData || snapshot.data!.docs.isEmpty) {
                  return Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: const [
                        Icon(
                          Icons.notifications_off_rounded,
                          size: 64,
                          color: AppColors.textSecondary,
                        ),
                        SizedBox(height: 12),
                        Text(
                          'Belum ada riwayat notifikasi.',
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w500,
                            color: AppColors.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  );
                }

                // Mengekstrak daftar notifikasi dari snapshot
                final List<QueryDocumentSnapshot> notifDocs =
                    snapshot.data!.docs;

                // Membangun daftar notifikasi
                return ListView.builder(
                  padding: const EdgeInsets.all(20),
                  itemCount: notifDocs.length,
                  itemBuilder: (context, index) {
                    final notifData =
                        notifDocs[index].data() as Map<String, dynamic>;
                    final String docId = notifDocs[index].id;
                    return _buildNotificationCard(notifData, docId, context);
                  },
                );
              },
            ),
    );
  }

  // Fungsi pembuat kartu notifikasi
  Widget _buildNotificationCard(
    Map<String, dynamic> notif,
    String docId,
    BuildContext context,
  ) {
    Color iconColor;
    Color bgColor;

    // Memetakan nilai properti dokumen ke variabel lokal dengan nilai default
    String status = notif['status'] ?? 'info';
    final String title = notif['title'] ?? 'Pemberitahuan';
    final String message = notif['message'] ?? '';

    // Logika cek untuk menandai jadwal sebagai terlewat jika pengingat diabaikan selama 5 menit
    if (status == 'pending' && notif['waktu_tampil'] != null) {
      final DateTime waktuTampil = (notif['waktu_tampil'] as Timestamp).toDate();
      final int selisihMenit = DateTime.now().difference(waktuTampil).inMinutes;

      // Jika sudah lewat atau sama dengan 5 menit
      if (selisihMenit >= 5) {
        // Eksekusi update database di latar belakang
        Future.microtask(() => _autoMarkAsMissed(docId, notif['jadwal_id']));

        // Ubah status di UI secara instan agar langsung jadi merah tanpa perlu nunggu loading
        status = 'terlewatkan';
      }
    }

    // Pengaturan warna dan ikon
    if (status == 'terlewatkan') {
      iconColor = AppColors.danger;
      bgColor = AppColors.danger.withValues(alpha: 0.1);
    } else if (status == 'selesai') {
      iconColor = AppColors.success;
      bgColor = AppColors.success.withValues(alpha: 0.1);
    } else {
      iconColor = AppColors.warning;
      bgColor = AppColors.warning.withValues(alpha: 0.1);
    }

    // InkWell dihapus dan diganti Container biasa karena tidak ada navigasi klik lagi
    return Container(
      margin: const EdgeInsets.only(bottom: 16),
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
              // Wadah lingkaran ikon visual notifikasi
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: bgColor,
                  shape: BoxShape.circle,
                ),
                child: Icon(Icons.alarm_rounded, color: iconColor, size: 24),
              ),
              const SizedBox(width: 14),
              // Konten teks
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        // Judul notifikasi
                        Expanded(
                          child: Text(
                            title,
                            style: const TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.bold,
                              color: AppColors.textPrimary,
                            ),
                          ),
                        ),
                        // Waktu tampilkan notifikasi
                        Text(
                          _formatTime(
                            notif['waktu_tampil'] ?? notif['created_at'],
                          ),
                          style: const TextStyle(
                            fontSize: 12,
                            color: AppColors.textSecondary,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    // Pesan notifikasi
                    Text(
                      message,
                      style: const TextStyle(
                        fontSize: 13,
                        color: AppColors.textSecondary,
                        height: 1.4,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),

          // Tombol "Tandai Selesai" jika status masih pending
          if (status == 'pending') ...[
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 12),
              child: Divider(height: 1, color: AppColors.primaryLight),
            ),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                TextButton.icon(
                  onPressed: () async {
                    try {
                      final batch = FirebaseFirestore.instance.batch();

                      final notifRef = FirebaseFirestore.instance
                          .collection('notifikasi')
                          .doc(docId);
                      batch.update(notifRef, {'status': 'selesai'});

                      if (notif['jadwal_id'] != null) {
                        final jadwalRef = FirebaseFirestore.instance
                            .collection('jadwal')
                            .doc(notif['jadwal_id']);
                        batch.update(jadwalRef, {'status': 'selesai'});
                      }

                      await batch.commit();
                    } catch (e) {
                      debugPrint("Gagal update status: $e");
                    }
                  },
                  icon: const Icon(
                    Icons.check_circle_outline_rounded,
                    color: AppColors.success,
                  ),
                  label: const Text(
                    'Tandai Selesai',
                    style: TextStyle(
                      color: AppColors.success,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  style: TextButton.styleFrom(
                    backgroundColor: AppColors.success.withValues(alpha: 0.1),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 8,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(8),
                    ),
                  ),
                ),
              ],
            ),
          ],

          // Indikator visual jika sudah selesai
          if (status == 'selesai') ...[
            const SizedBox(height: 12),
            Row(
              children: [
                const Icon(
                  Icons.check_circle_rounded,
                  size: 14,
                  color: AppColors.success,
                ),
                const SizedBox(width: 6),
                Text(
                  'Obat sudah diminum',
                  style: TextStyle(
                    fontSize: 12,
                    color: AppColors.success.withValues(alpha: 0.8),
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ],

          // Indikator visual jika terlewat
          if (status == 'terlewatkan') ...[
            const SizedBox(height: 12),
            Row(
              children: [
                const Icon(
                  Icons.cancel_rounded,
                  size: 14,
                  color: AppColors.danger,
                ),
                const SizedBox(width: 6),
                Text(
                  'Jadwal terlewat',
                  style: TextStyle(
                    fontSize: 12,
                    color: AppColors.danger.withValues(alpha: 0.8),
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
