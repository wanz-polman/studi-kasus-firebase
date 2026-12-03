import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:intl/intl.dart';
import '../../core/constants/colors.dart';
import '../../core/utils/snackbar.dart';
import 'add_drug_screen.dart';
import 'edit_drug_screen.dart';

// Widget DrugScreen
class DrugScreen extends StatefulWidget {
  const DrugScreen({super.key});

  @override
  State<DrugScreen> createState() => _DrugScreenState();
}

// State untuk DrugScreen
class _DrugScreenState extends State<DrugScreen> {
  // Peta bobot status untuk mempermudah pengurutan jadwal berdasarkan status
  final Map<String, int> _statusPriority = {
    'mendatang': 1,
    'selesai': 2,
    'terlewat': 3,
  };

  // Bangun tampilan halaman daftar obat
  @override
  Widget build(BuildContext context) {
    // Ambil context asli milik halaman DrugScreen di sini
    final rootPageContext = context;

    return Scaffold(
      backgroundColor: AppColors.primaryLight,
      body: Column(
        children: [
          // Header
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
                const Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  // Teks judul daftar obat
                  children: [
                    Text(
                      'Daftar Obat',
                      style: TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.w700,
                        color: AppColors.surface,
                      ),
                    ),
                  ],
                ),
                Row(
                  // Ikon tambah ke halaman tambah obat
                  children: [
                    IconButton(
                      icon: const Icon(
                        Icons.add_rounded,
                        color: AppColors.surface,
                        size: 26,
                        fontWeight: FontWeight.w700,
                      ),
                      onPressed: () {
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (context) => const AddDrugScreen(),
                          ),
                        );
                      },
                    ),
                  ],
                ),
              ],
            ),
          ),

          // Body
          Expanded(
            child: StreamBuilder<User?>(
              // Memantau perubahan status autentikasi pengguna secara real-time
              stream: FirebaseAuth.instance.authStateChanges(),
              builder: (context, authSnapshot) {
                final currentUser = authSnapshot.data;

                // Validasi jika pengguna tidak terautentikasi atau belum login
                if (currentUser == null) {
                  return const Center(
                    child: Text(
                      'Sesi login tidak valid.\nSilakan login kembali.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: AppColors.textSecondary),
                    ),
                  );
                }

                return StreamBuilder<QuerySnapshot>(
                  // Mengambil data obat dan mengurutkannya secara alfabetis dari A ke Z
                  stream: FirebaseFirestore.instance
                      .collection('obat')
                      .where('pengguna_id', isEqualTo: currentUser.uid)
                      .orderBy('nama_obat', descending: false)
                      .snapshots(),
                  builder: (context, snapshot) {
                    // State ketika data sedang dimuat dari Firestore
                    if (snapshot.connectionState == ConnectionState.waiting) {
                      return const Center(
                        child: CircularProgressIndicator(
                          color: AppColors.primary,
                        ),
                      );
                    }

                    // Penanganan error stream, seperti masalah hak akses/rules
                    if (snapshot.hasError) {
                      final err = snapshot.error.toString();
                      if (err.contains('PERMISSION_DENIED') ||
                          err.contains('permission-denied')) {
                        return const Center(
                          child: Text(
                            'Sesi telah berakhir.\nSilakan login kembali.',
                            textAlign: TextAlign.center,
                            style: TextStyle(color: AppColors.textSecondary),
                          ),
                        );
                      }
                      return Center(
                        child: Text(
                          'Terjadi kesalahan: ${snapshot.error}',
                          style: const TextStyle(color: AppColors.danger),
                        ),
                      );
                    }

                    // Tampilan jika data obat kosong
                    if (!snapshot.hasData || snapshot.data!.docs.isEmpty) {
                      return const Center(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(
                              Icons.medication_rounded,
                              size: 64,
                              color: AppColors.textSecondary,
                            ),
                            SizedBox(height: 12),
                            Text(
                              'Belum ada data obat',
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

                    final List<QueryDocumentSnapshot> drugDocs =
                        snapshot.data!.docs;

                    // Merender daftar obat menggunakan ListView berkemampuan recycling memory
                    return ListView.separated(
                      padding: const EdgeInsets.all(20),
                      itemCount: drugDocs.length,
                      separatorBuilder: (context, index) =>
                          const SizedBox(height: 12),
                      itemBuilder: (context, index) {
                        final obatData =
                            drugDocs[index].data() as Map<String, dynamic>;
                        final String docId = drugDocs[index].id;

                        // Tambahkan rootPageContext sebagai parameter tambahan ke widget builder
                        return _buildDrugCardFromCloud(
                          obatData,
                          docId,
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

  /// Widget Builder untuk merender card item setiap Obat beserta sub-stream jadwalnya
  Widget _buildDrugCardFromCloud(
    Map<String, dynamic> obat,
    String documentId,
    BuildContext rootPageContext,
  ) {
    return StatefulBuilder(
      builder: (BuildContext context, StateSetter cardState) {
        // Inisialisasi state ekspansi card riwayat jika belum ditentukan
        obat['isExpanded'] ??= false;
        final String namaObat = obat['nama_obat'] ?? 'Tanpa Nama';
        final String dosis = obat['dosis'] ?? '';
        final String aturanPakai = obat['aturan_pakai'] ?? '';
        final String resepBase64 = obat['resep_obat'] ?? '';
        final bool hasImage = resepBase64.trim().isNotEmpty;

        return StreamBuilder<QuerySnapshot>(
          // Sub-stream untuk mengambil jadwal terkait obat ini
          stream: FirebaseFirestore.instance
              .collection('jadwal')
              .where(
                'pengguna_id',
                isEqualTo: FirebaseAuth.instance.currentUser?.uid,
              )
              .where('obat_id', isEqualTo: documentId)
              .orderBy('tanggal', descending: false)
              .snapshots(),
          builder: (context, snapshot) {
            int totalJadwal = 0;
            List<Map<String, dynamic>> diprosesJadwal = [];

            if (snapshot.hasData) {
              totalJadwal = snapshot.data!.docs.length;

              // Salin list dokumen agar bisa di-sort secara lokal
              List<QueryDocumentSnapshot> sortedDocs = List.from(
                snapshot.data!.docs,
              );

              // Sorting untuk pengelompokkan: jam → status → tanggal → doc ID
              sortedDocs.sort((a, b) {
                final dataA = a.data() as Map<String, dynamic>;
                final dataB = b.data() as Map<String, dynamic>;

                // Urutkan berdasarkan jam (Prioritas utama agar grouping rentang waktu per jam berhasil)
                final String timeA = dataA['jam'] ?? '';
                final String timeB = dataB['jam'] ?? '';
                int timeCompare = timeA.compareTo(timeB);
                if (timeCompare != 0) return timeCompare;

                // Urutkan berdasarkan status (Mendatang -> Selesai -> Terlewat)
                final String statusA = dataA['status'] ?? 'mendatang';
                final String statusB = dataB['status'] ?? 'mendatang';
                int priorityA = _statusPriority[statusA] ?? 99;
                int priorityB = _statusPriority[statusB] ?? 99;
                int statusCompare = priorityA.compareTo(priorityB);
                if (statusCompare != 0) return statusCompare;

                // Urutkan berdasarkan tanggal
                final Timestamp dateA = dataA['tanggal'] as Timestamp;
                final Timestamp dateB = dataB['tanggal'] as Timestamp;
                int dateCompare = dateA.compareTo(dateB);
                if (dateCompare != 0) return dateCompare;

                // Jika tanggal, jam, dan status sama, urutkan berdasarkan doc ID
                return a.id.compareTo(b.id);
              });

              // Konversi dokumen yang sudah terurut ke format List Map lokal
              List<Map<String, dynamic>> rawJadwal = sortedDocs.map((doc) {
                final d = doc.data() as Map<String, dynamic>;
                final Timestamp ts = d['tanggal'] as Timestamp;
                return {
                  'dateTime': ts.toDate(),
                  'jam': d['jam']?.toString() ?? '-',
                  'status': d['status']?.toString() ?? 'mendatang',
                };
              }).toList();

              // Algoritma untuk menggabungkan jadwal berturut-turut yang memiliki jam dan status yang sama (Grouping Date)
              if (rawJadwal.isNotEmpty) {
                DateTime startDate = rawJadwal[0]['dateTime'];
                DateTime endDate = rawJadwal[0]['dateTime'];
                String currentJam = rawJadwal[0]['jam'];
                String currentStatus = rawJadwal[0]['status'];

                for (int i = 1; i < rawJadwal.length; i++) {
                  DateTime nextDate = rawJadwal[i]['dateTime'];
                  String nextJam = rawJadwal[i]['jam'];
                  String nextStatus = rawJadwal[i]['status'];

                  // Tambahkan pengecekan apakah tanggal berurutan (selisih 1 hari)
                  final int dayDiff = nextDate.difference(endDate).inDays;

                  if (nextJam == currentJam &&
                      nextStatus == currentStatus &&
                      dayDiff == 1) {
                    endDate = nextDate;
                  } else {
                    diprosesJadwal.add({
                      'start': startDate,
                      'end': endDate,
                      'jam': currentJam,
                      'status': currentStatus,
                    });
                    startDate = nextDate;
                    endDate = nextDate;
                    currentJam = nextJam;
                    currentStatus = nextStatus;
                  }
                }
                diprosesJadwal.add({
                  'start': startDate,
                  'end': endDate,
                  'jam': currentJam,
                  'status': currentStatus,
                });
              }
            }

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
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Thumbnail Gambar Resep Obat
                      GestureDetector(
                        onTap: () {
                          if (!hasImage) return;

                          // Menampilkan dialog pratinjau fullscreen yang telah dirapikan
                          showDialog(
                            context: context,
                            barrierColor: Colors.black87,
                            builder: (_) => Dialog.fullscreen(
                              backgroundColor: Colors.transparent,
                              child: Scaffold(
                                backgroundColor: Colors.transparent,
                                body: SafeArea(
                                  child: Stack(
                                    children: [
                                      // Konten Utama Gambar Tengah (Bisa Di-zoom / Pinch To Zoom)
                                      Center(
                                        child: Padding(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 16.0,
                                          ),
                                          child: Hero(
                                            tag: documentId,
                                            child: ClipRRect(
                                              borderRadius:
                                                  BorderRadius.circular(12),
                                              child: InteractiveViewer(
                                                minScale: 1.0,
                                                maxScale: 4.0,
                                                child: Image.memory(
                                                  base64Decode(resepBase64),
                                                  fit: BoxFit.contain,
                                                ),
                                              ),
                                            ),
                                          ),
                                        ),
                                      ),
                                      // Tombol close di pojok kanan atas
                                      Positioned(
                                        top: 16,
                                        right: 16,
                                        child: CircleAvatar(
                                          backgroundColor: Colors.white,
                                          radius: 20,
                                          child: IconButton(
                                            icon: const Icon(
                                              Icons.close_rounded,
                                              color: Colors.black,
                                              size: 22,
                                            ),
                                            onPressed: () =>
                                                Navigator.pop(context),
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          );
                        },
                        child: Container(
                          width: 44,
                          height: 44,
                          decoration: BoxDecoration(
                            color: AppColors.primaryLight,
                            borderRadius: BorderRadius.circular(12),
                            // Jika ada foto resep, tampilkan foto tersebut
                            image: hasImage
                                ? DecorationImage(
                                    image: MemoryImage(
                                      base64Decode(resepBase64),
                                    ),
                                    fit: BoxFit.cover,
                                  )
                                : null,
                          ),
                          // Jika tidak ada foto resep, tampilkan ikon obat
                          child: hasImage
                              ? null
                              : const Icon(
                                  Icons.medication_rounded,
                                  color: AppColors.primary,
                                  size: 22,
                                ),
                        ),
                      ),
                      const SizedBox(width: 14),
                      // Detail Informasi Teks Obat
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            // Nama obat
                            Text(
                              namaObat,
                              style: const TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.bold,
                                color: AppColors.textPrimary,
                              ),
                            ),
                            // Dosis dan aturan pakai
                            Text(
                              '$dosis - $aturanPakai',
                              style: const TextStyle(
                                fontSize: 13,
                                color: AppColors.textSecondary,
                              ),
                            ),
                            const SizedBox(height: 6),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                color: AppColors.primaryLight,
                                borderRadius: BorderRadius.circular(8),
                              ),
                              // Total jadwal pada obat tersebut
                              child: Text(
                                'Total Jadwal : $totalJadwal',
                                style: const TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                  color: AppColors.primary,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      // Kolom Aksi (Context Menu dan Trigger Accordion)
                      Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          SizedBox(
                            width: 32,
                            height: 32,
                            child: PopupMenuButton<String>(
                              icon: const Icon(
                                Icons.more_vert_rounded,
                                color: AppColors.textSecondary,
                                size: 22,
                              ),
                              padding: EdgeInsets.zero,
                              constraints: const BoxConstraints(),
                              onSelected: (value) {
                                // Masuk ke halaman edit data obat
                                if (value == 'edit') {
                                  Navigator.push(
                                    context,
                                    MaterialPageRoute(
                                      builder: (context) => EditDrugScreen(
                                        drugId: documentId,
                                        initialData: obat,
                                      ),
                                    ),
                                  );
                                }
                                // Masuk ke dialog hapus data obat
                                else if (value == 'hapus') {
                                  showDialog(
                                    context: context,
                                    builder: (dialogContext) => AlertDialog(
                                      title: const Text('Hapus Obat'),
                                      content: const Text(
                                        'Apakah Anda yakin ingin menghapus obat ini beserta jadwalnya?',
                                      ),
                                      actions: [
                                        // Tombol batal
                                        TextButton(
                                          onPressed: () =>
                                              Navigator.pop(dialogContext),
                                          child: const Text('Batal'),
                                        ),
                                        // Tombol hapus
                                        TextButton(
                                          onPressed: () async {
                                            Navigator.pop(dialogContext);

                                            try {
                                              // Jalankan proses hapus dokumen utama dari collection 'obat'
                                              await FirebaseFirestore.instance
                                                  .collection('obat')
                                                  .doc(documentId)
                                                  .delete();

                                              // Hapus sub-dokumen jadwal yang terkait
                                              final jadwalDocs =
                                                  await FirebaseFirestore
                                                      .instance
                                                      .collection('jadwal')
                                                      .where(
                                                        'pengguna_id',
                                                        isEqualTo:
                                                            FirebaseAuth
                                                                .instance
                                                                .currentUser
                                                                ?.uid,
                                                      )
                                                      .where(
                                                        'obat_id',
                                                        isEqualTo: documentId,
                                                      )
                                                      .get();

                                              for (var doc in jadwalDocs.docs) {
                                                await doc.reference.delete();
                                              }

                                              if (rootPageContext.mounted) {
                                                showSnackbar(
                                                  rootPageContext,
                                                  'Obat dan jadwal berhasil dihapus!',
                                                );
                                              }
                                            } catch (e) {
                                              if (rootPageContext.mounted) {
                                                showSnackbar(
                                                  rootPageContext,
                                                  'Gagal menghapus data: $e',
                                                  isError: true,
                                                );
                                              }
                                            }
                                          },
                                          child: const Text(
                                            'Hapus',
                                            style: TextStyle(
                                              color: AppColors.danger,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  );
                                }
                              },
                              // Daftar pilihan menu
                              itemBuilder: (context) => [
                                // Edit data obat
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
                                // Hapus data obat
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
                                      Text(
                                        'Hapus',
                                        style: TextStyle(
                                          color: AppColors.danger,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 0),
                          // Tombol ekspansi riwayat konsumsi obat
                          SizedBox(
                            width: 32,
                            height: 32,
                            child: IconButton(
                              icon: Icon(
                                obat['isExpanded']
                                    ? Icons.keyboard_arrow_up_rounded
                                    : Icons.keyboard_arrow_down_rounded,
                                color: AppColors.accent,
                                size: 24,
                              ),
                              padding: EdgeInsets.zero,
                              constraints: const BoxConstraints(),
                              onPressed: () => cardState(() {
                                obat['isExpanded'] = !obat['isExpanded'];
                              }),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                  // Bagian Accordion
                  if (obat['isExpanded']) ...[
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 10),
                      child: Divider(
                        color: AppColors.primaryLight,
                        thickness: 1,
                      ),
                    ),
                    const Row(
                      children: [
                        Icon(
                          Icons.history_rounded,
                          size: 16,
                          color: AppColors.textPrimary,
                          fontWeight: FontWeight.bold,
                        ),
                        SizedBox(width: 6),
                        Text(
                          'Riwayat Jadwal Minum',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            color: AppColors.textPrimary,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),

                    // Validasi jika data jadwal kosong atau sedang memuat
                    if (snapshot.connectionState == ConnectionState.waiting)
                      const Center(
                        child: Padding(
                          padding: EdgeInsets.symmetric(vertical: 12),
                          child: SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: AppColors.primary,
                            ),
                          ),
                        ),
                      )
                    else if (diprosesJadwal.isEmpty)
                      // Tampilan jika riwayat jadwal obat ini masih kosong di database
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.symmetric(
                          vertical: 16,
                          horizontal: 12,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.primaryLight.withValues(alpha: 0.15),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: const Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(
                              Icons.info_outline_rounded,
                              size: 16,
                              color: AppColors.textSecondary,
                            ),
                            SizedBox(width: 8),
                            Text(
                              'Belum ada data jadwal pada obat ini.',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w500,
                                color: AppColors.textSecondary,
                              ),
                            ),
                          ],
                        ),
                      )
                    else
                      // Jika data jadwal ada, render list
                      ...diprosesJadwal.map((item) {
                        Color statusColor = item['status'] == 'selesai'
                            ? AppColors.success
                            : (item['status'] == 'terlewat'
                                  ? AppColors.danger
                                  : AppColors.info);

                        // Format tanggal Indonesia
                        final String formatStart = DateFormat(
                          'dd MMMM yyyy',
                          'id',
                        ).format(item['start']);
                        final String formatEnd = DateFormat(
                          'dd MMMM yyyy',
                          'id',
                        ).format(item['end']);

                        // Format tanggal gabungan awal dan akhir
                        final String displayTextTgl = formatStart == formatEnd
                            ? formatStart
                            : '$formatStart - $formatEnd';

                        return Container(
                          margin: const EdgeInsets.symmetric(vertical: 5),
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: AppColors.primaryLight.withValues(
                              alpha: 0.3,
                            ),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: AppColors.primaryLight,
                              width: 0.8,
                            ),
                          ),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.center,
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    // Tampilkan tanggal jadwal
                                    Text(
                                      displayTextTgl,
                                      style: const TextStyle(
                                        fontSize: 13,
                                        fontWeight: FontWeight.w600,
                                        color: AppColors.textPrimary,
                                      ),
                                    ),
                                    const SizedBox(height: 4),
                                    Row(
                                      children: [
                                        // Ikon jam
                                        const Icon(
                                          Icons.access_time_rounded,
                                          size: 13,
                                          color: AppColors.textSecondary,
                                        ),
                                        const SizedBox(width: 4),
                                        // Jam jadwal
                                        Text(
                                          'Pukul ${item['jam']}',
                                          style: const TextStyle(
                                            fontSize: 12,
                                            color: AppColors.textSecondary,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 12),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 6,
                                ),
                                decoration: BoxDecoration(
                                  color: statusColor.withValues(alpha: 0.12),
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Text(
                                  item['status']!.toUpperCase(),
                                  style: TextStyle(
                                    color: statusColor,
                                    fontSize: 10,
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: 0.5,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        );
                      }),
                  ],
                ],
              ),
            );
          },
        );
      },
    );
  }
}
