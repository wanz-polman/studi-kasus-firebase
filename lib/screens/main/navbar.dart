import 'package:flutter/material.dart';
import 'package:medtime/core/constants/colors.dart';

// Navbar aplikasi
class Navbar extends StatelessWidget {
  // Indeks halaman aktif dari MainScreen
  final int selectedIndex;

  // Fungsi yang dipanggil saat item navbar diklik
  final Function(int) onItemTapped;

  const Navbar({
    super.key,
    required this.selectedIndex,
    required this.onItemTapped,
  });

  // Bangun navbar aplikasi
  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.surface,
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.05),
            blurRadius: 10,
            offset: const Offset(0, -5),
          ),
        ],
      ),
      child: SafeArea(
        top: false,
        bottom: true,
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceAround,
            children: [
              // Item Beranda
              Expanded(child: _navItem(Icons.home_rounded, "Beranda", 0)),
              // Item Obat
              Expanded(child: _navItem(Icons.medication_rounded, "Obat", 1)),
              // Item Jadwal
              Expanded(
                child: _navItem(Icons.calendar_month_rounded, "Jadwal", 2),
              ),
              // Item Akun
              Expanded(child: _navItem(Icons.person_rounded, "Akun", 3)),
            ],
          ),
        ),
      ),
    );
  }

  // Bangun item navbar
  Widget _navItem(IconData icon, String label, int index) {
    // Cek kesamaan indeks untuk menentukan status aktif menu saat ini
    bool isActive = selectedIndex == index;
    return GestureDetector(
      // Picu callback navigasi ke MainScreen saat item diklik
      onTap: () => onItemTapped(index),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          // Ikon
          Icon(
            icon,
            color: isActive ? AppColors.primary : AppColors.textSecondary,
            size: 24,
          ),
          const SizedBox(height: 4),
          // Teks
          Text(
            label,
            style: TextStyle(
              fontSize: 11,
              fontWeight: isActive ? FontWeight.w600 : FontWeight.w400,
              color: isActive ? AppColors.primary : AppColors.textSecondary,
            ),
          ),
        ],
      ),
    );
  }
}
