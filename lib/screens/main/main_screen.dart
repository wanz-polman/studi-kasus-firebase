import 'package:flutter/material.dart';
import 'package:medtime/screens/account/account_screen.dart';
import 'package:medtime/screens/schedule/schedule_screen.dart';
import 'navbar.dart';
import '../home/home_screen.dart';
import '../drug/drug_screen.dart';

// Widget MainScreen
class MainScreen extends StatefulWidget {
  const MainScreen({super.key});

  @override
  State<MainScreen> createState() => _MainScreenState();
}

// State untuk MainScreen
class _MainScreenState extends State<MainScreen> {
  // Indeks halaman saat ini dimulai dari nol
  int _currentNavIndex = 0;

  List<Widget> get _screens => [
    // Halaman beranda aplikasi
    HomeScreen(
      // Pindah ke halaman daftar obat
      onNavigateToDrugs: () {
        setState(() {
          _currentNavIndex = 1;
        });
      },
    ),
    // Halaman daftar obat
    const DrugScreen(),
    // Halaman jadwal
    const ScheduleScreen(),
    // Halaman akun
    const AccountScreen(),
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      // Menjaga posisi halaman saat ini
      body: IndexedStack(index: _currentNavIndex, children: _screens),
      // Menampilkan navigasi bawah aplikasi
      bottomNavigationBar: Navbar(
        selectedIndex: _currentNavIndex,
        onItemTapped: (index) {
          // Perbarui indeks saat item navbar ditekan
          setState(() {
            _currentNavIndex = index;
          });
        },
      ),
    );
  }
}
