import 'dart:convert';
import 'package:flutter/material.dart';
import '../screens/user/dashboard_screen.dart';
import '../screens/user/my_vehicles_screen.dart';
import '../screens/user/book_service_screen.dart';
import '../screens/user/billing_screen.dart';
import '../screens/auth/login_screen.dart';
import '../screens/user/user_settings_screen.dart';
import '../screens/user/support_screen.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

class DashboardLayout extends StatefulWidget {
  final Widget child;
  final String currentRoute;

  const DashboardLayout({
    super.key,
    required this.child,
    required this.currentRoute,
  });

  @override
  State<DashboardLayout> createState() => _DashboardLayoutState();
}

class _DashboardLayoutState extends State<DashboardLayout> {
  final FirebaseFirestore _db = FirebaseFirestore.instance;
  final FirebaseAuth _auth = FirebaseAuth.instance;
  
  String _userName = "User";
  String? _userAvatarUrl;
  String _platformName = "CarWash";
  String? _logoUrl;
  
  @override
  void initState() {
    super.initState();
    _fetchData();
  }
  
  Future<void> _fetchData() async {
    final user = _auth.currentUser;
    if (user != null) {
      final doc = await _db.collection('users').doc(user.uid).get();
      if (doc.exists && mounted) {
        setState(() {
          _userName = doc.data()?['fullName'] ?? "User";
          _userAvatarUrl = doc.data()?['photoUrl'] ?? doc.data()?['profileImageUrl'];
        });
        final cId = doc.data()?['centerId'];
        if (cId != null) {
          final centerDoc = await _db.collection('car_wash_centers').doc(cId).get();
          if (centerDoc.exists && mounted) {
            setState(() {
              _platformName = centerDoc.data()?['platformDisplayName'] ?? "CarWash";
              _logoUrl = centerDoc.data()?['logoUrl'];
            });
          }
        } else {
          final centerDocs = await _db.collection('car_wash_centers').limit(1).get();
          if (centerDocs.docs.isNotEmpty && mounted) {
            setState(() {
              _platformName = centerDocs.docs.first.data()['platformDisplayName'] ?? "CarWash";
              _logoUrl = centerDocs.docs.first.data()['logoUrl'];
            });
          }
        }
      }
    }
  }

  void _logout() async {
    await _auth.signOut();
    if (mounted) {
      Navigator.pushAndRemoveUntil(
        context,
        MaterialPageRoute(builder: (context) => const LoginScreen()),
        (route) => false,
      );
    }
  }

  int get _currentIndex {
    switch (widget.currentRoute) {
      case '/dashboard': return 0;
      case '/vehicles': return 1;
      case '/book': return 2;
      case '/billing': return 3;
      case '/settings': return 4;
      default: return 0;
    }
  }

  void _onBottomNavTapped(int index) {
    if (index == _currentIndex) return;
    String route;
    Widget screen;
    switch (index) {
      case 0: route = '/dashboard'; screen = const DashboardScreen(); break;
      case 1: route = '/vehicles'; screen = const MyVehiclesScreen(); break;
      case 2: route = '/book'; screen = const BookServiceScreen(); break;
      case 3: route = '/billing'; screen = const BillingScreen(); break;
      case 4: route = '/settings'; screen = const UserSettingsScreen(); break;
      default: return;
    }
    Navigator.pushReplacement(
      context,
      MaterialPageRoute(builder: (context) => screen),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDesktop = MediaQuery.of(context).size.width >= 768;

    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      appBar: isDesktop ? null : AppBar(
        title: Text(_platformName, style: const TextStyle(color: Color(0xFF0F172A), fontSize: 16, fontWeight: FontWeight.bold)),
        backgroundColor: Colors.white,
        elevation: 0,
        centerTitle: false,
        actions: [
          IconButton(
            icon: const Icon(Icons.notifications_outlined, color: Color(0xFF0F172A)),
            onPressed: () {},
          ),
          Padding(
            padding: const EdgeInsets.only(right: 16.0),
            child: Center(
              child: CircleAvatar(
                radius: 14,
                backgroundColor: const Color(0xFFE2E8F0),
                backgroundImage: _userAvatarUrl != null && _userAvatarUrl!.isNotEmpty
                    ? (_userAvatarUrl!.startsWith('data:')
                        ? MemoryImage(base64Decode(_userAvatarUrl!.split(',').last)) as ImageProvider
                        : NetworkImage(_userAvatarUrl!))
                    : null,
                child: _userAvatarUrl == null || _userAvatarUrl!.isEmpty
                    ? const Icon(Icons.person, size: 16, color: Color(0xFF94A3B8))
                    : null,
              ),
            ),
          ),
        ],
      ),
      body: Row(
        children: [
          if (isDesktop) _buildSidebar(context),
          Expanded(child: widget.child),
        ],
      ),
      bottomNavigationBar: isDesktop ? null : Container(
        decoration: BoxDecoration(
          color: Colors.white,
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(0.05),
              blurRadius: 10,
              offset: const Offset(0, -5),
            ),
          ],
        ),
        child: BottomNavigationBar(
          currentIndex: _currentIndex,
          onTap: _onBottomNavTapped,
          type: BottomNavigationBarType.fixed,
          backgroundColor: Colors.white,
          selectedItemColor: Colors.white,
          unselectedItemColor: const Color(0xFF64748B),
          showUnselectedLabels: true,
          selectedLabelStyle: const TextStyle(fontSize: 10, fontWeight: FontWeight.bold),
          unselectedLabelStyle: const TextStyle(fontSize: 10),
          elevation: 0,
          items: [
            _buildBottomNavItem(0, Icons.home_filled, "Home"),
            _buildBottomNavItem(1, Icons.directions_car_outlined, "Vehicles"),
            _buildBottomNavItem(2, Icons.calendar_today_outlined, "Bookings"),
            _buildBottomNavItem(3, Icons.account_balance_wallet_outlined, "Billing"),
            _buildBottomNavItem(4, Icons.person_outline, "Profile"),
          ],
        ),
      ),
    );
  }

  BottomNavigationBarItem _buildBottomNavItem(int index, IconData icon, String label) {
    final isSelected = _currentIndex == index;
    return BottomNavigationBarItem(
      icon: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        margin: const EdgeInsets.only(bottom: 4),
        decoration: BoxDecoration(
          color: isSelected ? const Color(0xFF5EEAD4) : Colors.transparent, // Cyan pill
          borderRadius: BorderRadius.circular(12),
        ),
        child: Icon(icon, color: isSelected ? const Color(0xFF0F172A) : const Color(0xFF64748B)),
      ),
      label: label,
    );
  }

  Widget _buildSidebar(BuildContext context) {
    return Container(
      width: 260,
      color: const Color(0xFFF1F5F9),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.all(24.0),
            child: Row(
              children: [
                if (_logoUrl != null && _logoUrl!.isNotEmpty)
                  CircleAvatar(radius: 12, backgroundImage: NetworkImage(_logoUrl!), backgroundColor: Colors.transparent)
                else
                  const Icon(Icons.waves, color: Color(0xFF38BDF8), size: 24),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    _platformName,
                    style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Color(0xFF0F172A)),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          _buildNavItem(
            context,
            icon: Icons.dashboard_outlined,
            label: "Dashboard",
            route: '/dashboard',
          ),
          _buildNavItem(
            context,
            icon: Icons.directions_car_outlined,
            label: "My Vehicles",
            route: '/vehicles',
          ),
          _buildNavItem(
            context,
            icon: Icons.local_car_wash_outlined,
            label: "Book a Wash",
            route: '/book',
          ),
          _buildNavItem(
            context,
            icon: Icons.account_balance_wallet_outlined,
            label: "Billing",
            route: '/billing',
          ),
          const Spacer(),
          const Divider(height: 1, color: Color(0xFFE2E8F0)),
          const SizedBox(height: 16),
          _buildNavItem(
            context,
            icon: Icons.settings_outlined,
            label: "Settings",
            route: '/settings',
            isBottomItem: true,
          ),
          _buildNavItem(
            context,
            icon: Icons.help_outline,
            label: "Support",
            route: '/support',
            isBottomItem: true,
          ),
          const SizedBox(height: 16),
          const Divider(height: 1, color: Color(0xFFE2E8F0)),
          const SizedBox(height: 8),
          _buildNavItem(
            context,
            icon: Icons.logout,
            label: "Log Out",
            route: '/logout',
            isBottomItem: true,
          ),
          const SizedBox(height: 8),
        ],
      ),
    );
  }

  Widget _buildNavItem(
    BuildContext context, {
    required IconData icon,
    required String label,
    required String route,
    bool isBottomItem = false,
  }) {
    final bool isActive = widget.currentRoute == route;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 4.0),
      child: InkWell(
        onTap: () {
          if (route == '/logout') {
            _logout();
          } else if (route == '/dashboard' && widget.currentRoute != '/dashboard') {
            Navigator.pushReplacement(
              context,
              MaterialPageRoute(builder: (context) => const DashboardScreen()),
            );
          } else if (route == '/vehicles' && widget.currentRoute != '/vehicles') {
            Navigator.pushReplacement(
              context,
              MaterialPageRoute(builder: (context) => const MyVehiclesScreen()),
            );
          } else if (route == '/book' && widget.currentRoute != '/book') {
            Navigator.pushReplacement(
              context,
              MaterialPageRoute(
                builder: (context) => const BookServiceScreen(),
              ),
            );
          } else if (route == '/billing' && widget.currentRoute != '/billing') {
            Navigator.pushReplacement(
              context,
              MaterialPageRoute(builder: (context) => const BillingScreen()),
            );
          } else if (route == '/settings' && widget.currentRoute != '/settings') {
            Navigator.pushReplacement(
              context,
              MaterialPageRoute(builder: (context) => const UserSettingsScreen()),
            );
          } else if (route == '/support' && widget.currentRoute != '/support') {
            Navigator.pushReplacement(
              context,
              MaterialPageRoute(builder: (context) => const SupportScreen()),
            );
          }
        },
        borderRadius: BorderRadius.circular(6),
        child: Container(
          decoration: BoxDecoration(
            color: isActive ? const Color(0xFF38BDF8) : Colors.transparent,
            borderRadius: BorderRadius.circular(6),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          child: Row(
            children: [
              Icon(
                icon,
                size: 20,
                color: isActive ? Colors.white : const Color(0xFF475569),
              ),
              const SizedBox(width: 12),
              Text(
                label,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: isActive ? FontWeight.w600 : FontWeight.w500,
                  color: isActive ? Colors.white : const Color(0xFF475569),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

}
