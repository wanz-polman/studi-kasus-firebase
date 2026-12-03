import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:intl/intl.dart';
import 'package:medtime/screens/schedule/add_schedule_screen.dart';
import 'package:medtime/screens/schedule/edit_schedule_screen.dart';
import '../../core/constants/colors.dart';
import '../../core/utils/snackbar.dart';

// Widget ScheduleScreen
class ScheduleScreen extends StatefulWidget {
  const ScheduleScreen({super.key});

  @override
  State<ScheduleScreen> createState() => _ScheduleScreenState();
}

// State untuk ScheduleScreen
class _ScheduleScreenState extends State<ScheduleScreen> {
  // Filter kategori aktif, bawaannya menampilkan semua jadwal
  String _selectedCategory = 'semua';

  // Peta bobot status untuk mempermudah pengurutan jadwal berdasarkan status
  final Map<String, int> _statusPriority = {
    'mendatang': 1,
    'selesai': 2,
    'terlewat': 3,
  };

  @override
  Widget build(BuildContext context) {
    // Simpan context halaman utama di sini, sebelum masuk ke builder dialog
    final rootPageContext = context;

    return Scaffold(
      backgroundColor: AppColors.primaryLight,
      body: Column(
        children: [
          // Header dan filter status berdasarkan status
          Container(
            width: double.infinity,
            padding: const EdgeInsets.only(top: 60, bottom: 20),
            decoration: const BoxDecoration(
              color: AppColors.primary,
              borderRadius: BorderRadius.vertical(bottom: Radius.circular(24)),
            ),
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 24),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      // Judul halaman daftar jadwal
                      const Text(
                        'Daftar Jadwal',
                        style: TextStyle(
                          fontSize: 22,
                          fontWeight: FontWeight.w700,
                          color: AppColors.surface,
                        ),
                      ),
                      // Tombol tambah jadwal
                      IconButton(
                        icon: const Icon(
                          Icons.add_rounded,
                          color: AppColors.surface,
                          size: 26,
                        ),
                        onPressed: () => Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (context) => const AddScheduleScreen(),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                // Scroll horizontal filter status
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 24),
                  child: Row(
                    children: [
                      _buildCategoryChip('semua', 'Semua'),
                      _buildCategoryChip('terlewat', 'Terlewat'),
                      _buildCategoryChip('selesai', 'Selesai'),
                      _buildCategoryChip('mendatang', 'Mendatang'),
                    ],
                  ),
                ),
              ],
            ),
          ),

          // Konten halaman daftar jadwal
          Expanded(
            child: StreamBuilder<QuerySnapshot>(
              // Mengambil data jadwal pengguna secara realtime
              stream: FirebaseFirestore.instance
                  .collection('jadwal')
                  .where(
                    'pengguna_id',
                    isEqualTo: FirebaseAuth.instance.currentUser?.uid,
                  )
                  .snapshots(),
              builder: (context, snapshot) {
                // Jika data sedang dimuat, tampilkan loading
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return const Center(
                    child: CircularProgressIndicator(color: AppColors.primary),
                  );
                }

                // Jika data tidak ditemukan atau kosong, tampilkan pesan
                if (!snapshot.hasData || snapshot.data!.docs.isEmpty) {
                  return const Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          Icons.calendar_month_rounded,
                          size: 64,
                          color: AppColors.textSecondary,
                        ),
                        SizedBox(height: 12),
                        Text(
                          'Belum ada data jadwal',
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

                // Jika data ditemukan, tampilkan daftar jadwal
                return FutureBuilder<QuerySnapshot>(
                  future: FirebaseFirestore.instance
                      .collection('obat')
                      .where(
                        'pengguna_id',
                        isEqualTo: FirebaseAuth.instance.currentUser?.uid,
                      )
                      .get(),
                  builder: (context, obatSnapshot) {
                    // Jika data obat sedang dimuat, tampilkan loading
                    if (!obatSnapshot.hasData) {
                      return const Center(
                        child: CircularProgressIndicator(
                          color: AppColors.primary,
                        ),
                      );
                    }

                    // Mapping ID obat ke nama obat
                    final Map<String, String> obatMap = {
                      for (var doc in obatSnapshot.data!.docs)
                        doc.id:
                            (doc.data() as Map<String, dynamic>)['nama_obat'] ??
                            'Tanpa Nama Obat',
                    };

                    // Ambil daftar dokumen jadwal mentah
                    List<DocumentSnapshot> docs = snapshot.data!.docs;

                    // Filter kategori lokal berdasarkan pilihan pengguna
                    if (_selectedCategory != 'semua') {
                      docs = docs
                          .where((doc) => doc['status'] == _selectedCategory)
                          .toList();
                    }

                    // Jika tidak ada jadwal sesuai kategori, tampilkan pesan
                    if (docs.isEmpty) {
                      return const Center(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(
                              Icons.calendar_month_rounded,
                              size: 64,
                              color: AppColors.textSecondary,
                            ),
                            SizedBox(height: 12),
                            Text(
                              'Tidak ada jadwal untuk kategori ini',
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

                    // Proses sorting lengkap
                    docs.sort((a, b) {
                      final dataA = a.data() as Map<String, dynamic>;
                      final dataB = b.data() as Map<String, dynamic>;

                      // Urutkan tanggal dari yang paling awal
                      final Timestamp dateA = dataA['tanggal'] as Timestamp;
                      final Timestamp dateB = dataB['tanggal'] as Timestamp;
                      int dateCompare = dateA.compareTo(dateB);
                      if (dateCompare != 0) return dateCompare;

                      // Jika tanggal sama, urutkan jam paling awal
                      final String timeA = dataA['jam'] ?? '';
                      final String timeB = dataB['jam'] ?? '';
                      int timeCompare = timeA.compareTo(timeB);
                      if (timeCompare != 0) return timeCompare;

                      // Jika tanggal dan jam sama, urutkan status (mendatang -> selesai -> terlewat)
                      final String statusA = dataA['status'] ?? 'mendatang';
                      final String statusB = dataB['status'] ?? 'mendatang';
                      int priorityA = _statusPriority[statusA] ?? 99;
                      int priorityB = _statusPriority[statusB] ?? 99;
                      int statusCompare = priorityA.compareTo(priorityB);
                      if (statusCompare != 0) return statusCompare;

                      // Jika tanggal, jam, dan status sama, urutkan berdasarkan abjad nama obat
                      final String namaA = obatMap[dataA['obat_id']] ?? '';
                      final String namaB = obatMap[dataB['obat_id']] ?? '';
                      int namaCompare = namaA.toLowerCase().compareTo(
                        namaB.toLowerCase(),
                      );
                      if (namaCompare != 0) return namaCompare;

                      return a.id.compareTo(b.id);
                    });

                    // Tampilkan list terurut yang sudah optimal
                    return ListView.separated(
                      padding: const EdgeInsets.all(20),
                      itemCount: docs.length,
                      separatorBuilder: (context, index) =>
                          const SizedBox(height: 12),
                      itemBuilder: (context, index) {
                        final data = docs[index].data() as Map<String, dynamic>;

                        // Nama obat langsung diambil dari memori lokal
                        final String namaObat =
                            obatMap[data['obat_id']] ?? 'Obat Tidak Ditemukan';

                        final Timestamp ts = data['tanggal'] as Timestamp;
                        final String dateStr = DateFormat(
                          'dd MMM yyyy',
                          'id',
                        ).format(ts.toDate());

                        return _buildScheduleCard(
                          {
                            'name': namaObat,
                            'category': data['status'],
                            'date': dateStr,
                            'time': data['jam'],
                          },
                          data,
                          docs[index].id,
                          rootPageContext,
                        );
                      },
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  // Widget pembentuk tombol filter kategori
  Widget _buildCategoryChip(String categoryKey, String label) {
    final bool isActive = _selectedCategory == categoryKey;
    return GestureDetector(
      onTap: () => setState(() => _selectedCategory = categoryKey),
      child: Container(
        margin: const EdgeInsets.only(right: 8),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          color: isActive
              ? AppColors.surface
              : AppColors.surface.withValues(alpha: 0.15),
          borderRadius: BorderRadius.circular(20),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 13,
            fontWeight: isActive ? FontWeight.w700 : FontWeight.w500,
            color: isActive ? AppColors.primary : AppColors.surface,
          ),
        ),
      ),
    );
  }

  // Widget pembentuk komponen item kartu jadwal pengingat obat
  Widget _buildScheduleCard(
    Map<String, dynamic> schedule,
    Map<String, dynamic> rawData,
    String docId,
    BuildContext rootPageContext,
  ) {
    final String status = schedule['category'] ?? 'mendatang';

    Color statusColor = status == 'selesai'
        ? AppColors.success
        : (status == 'terlewat' ? AppColors.danger : AppColors.info);

    return Container(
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
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: AppColors.primaryLight,
              borderRadius: BorderRadius.circular(12),
            ),
            child: const Icon(
              Icons.access_time_rounded,
              color: AppColors.accent,
              size: 24,
            ),
          ),
          const SizedBox(width: 14),

          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Nama obat
                Text(
                  schedule['name'] ?? '',
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: AppColors.textPrimary,
                  ),
                ),
                const SizedBox(height: 4),
                // Tanggal dan jam jadwal
                Text(
                  '${schedule['date']} - ${schedule['time']}',
                  style: const TextStyle(
                    fontSize: 13,
                    color: AppColors.textSecondary,
                  ),
                ),
                const SizedBox(height: 8),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: statusColor.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  // Status jadwal
                  child: Text(
                    status.toUpperCase(),
                    style: TextStyle(
                      color: statusColor,
                      fontSize: 10,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ],
            ),
          ),

          // Pop up menu edit dan hapus jadwal
          PopupMenuButton<String>(
            icon: const Icon(
              Icons.more_vert_rounded,
              color: AppColors.textSecondary,
              size: 22,
            ),
            onSelected: (value) {
              // Edit jadwal, diarahkan ke halaman edit jadwal
              if (value == 'edit') {
                Navigator.push(
                  rootPageContext,
                  MaterialPageRoute(
                    builder: (context) => EditScheduleScreen(
                      scheduleId: docId,
                      initialData: rawData,
                    ),
                  ),
                );
              }
              // Hapus jadwal, tampilkan dialog konfirmasi
              else if (value == 'hapus') {
                showDialog(
                  context: rootPageContext,
                  builder: (dialogContext) => AlertDialog(
                    title: const Text('Hapus Jadwal'),
                    content: const Text(
                      'Apakah Anda yakin ingin menghapus jadwal ini?',
                    ),
                    actions: [
                      TextButton(
                        onPressed: () => Navigator.pop(dialogContext),
                        child: const Text('Batal'),
                      ),
                      TextButton(
                        onPressed: () async {
                          Navigator.pop(dialogContext);

                          try {
                            await FirebaseFirestore.instance
                                .collection('jadwal')
                                .doc(docId)
                                .delete();

                            final notifSnapshot = await FirebaseFirestore
                                .instance
                                .collection('notifikasi')
                                .where(
                                  'pengguna_id',
                                  isEqualTo:
                                      FirebaseAuth.instance.currentUser?.uid,
                                )
                                .where('jadwal_id', isEqualTo: docId)
                                .get();

                            for (var doc in notifSnapshot.docs) {
                              await doc.reference.delete();
                            }

                            // Gunakan rootPageContext
                            if (rootPageContext.mounted) {
                              showSnackbar(
                                rootPageContext,
                                'Jadwal dan pengingat berhasil dihapus!',
                              );
                            }
                          } catch (e) {
                            debugPrint("Gagal menghapus jadwal: $e");
                            if (rootPageContext.mounted) {
                              showSnackbar(
                                rootPageContext,
                                'Gagal menghapus jadwal: $e',
                                isError: true,
                              );
                            }
                          }
                        },
                        child: const Text(
                          'Hapus',
                          style: TextStyle(color: AppColors.danger),
                        ),
                      ),
                    ],
                  ),
                );
              }
            },
            itemBuilder: (context) => [
              // Tombol edit
              const PopupMenuItem(
                value: 'edit',
                child: Row(
                  children: [
                    Icon(Icons.edit_outlined, size: 18),
                    SizedBox(width: 8),
                    Text('Edit'),
                  ],
                ),
              ),
              // Tombol hapus
              const PopupMenuItem(
                value: 'hapus',
                child: Row(
                  children: [
                    Icon(
                      Icons.delete_outline_rounded,
                      size: 18,
                      color: AppColors.danger,
                    ),
                    SizedBox(width: 8),
                    Text('Hapus', style: TextStyle(color: AppColors.danger)),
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
