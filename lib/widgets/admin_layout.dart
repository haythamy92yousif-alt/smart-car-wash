import 'package:flutter/material.dart';
import '../screens/admin/admin_dashboard_screen.dart';
import '../screens/admin/users_screen.dart';
import '../screens/admin/services_screen.dart';
import '../screens/admin/analytics_screen.dart';
import '../screens/admin/financial_screen.dart';
import '../screens/admin/settings_screen.dart';
import '../screens/auth/login_screen.dart';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

class AdminLayout extends StatefulWidget {
  final Widget child;
  final String currentRoute;

  const AdminLayout({
    super.key,
    required this.child,
    required this.currentRoute,
  });

  @override
  State<AdminLayout> createState() => _AdminLayoutState();
}

class _AdminLayoutState extends State<AdminLayout> {
  final FirebaseFirestore _db = FirebaseFirestore.instance;
  final FirebaseAuth _auth = FirebaseAuth.instance;
  String _displayName = "CarWash Admin";
  String? _logoUrl;

  @override
  void initState() {
    super.initState();
    _fetchCenterData();
  }

  Future<void> _fetchCenterData() async {
    final user = _auth.currentUser;
    if (user != null) {
      final doc = await _db.collection('users').doc(user.uid).get();
      if (doc.exists && mounted) {
        final centerId = doc.data()?['centerId'];
        if (centerId != null) {
          final centerDoc = await _db.collection('car_wash_centers').doc(centerId).get();
          if (centerDoc.exists && mounted) {
            setState(() {
              _displayName = centerDoc.data()?['platformDisplayName'] ?? "CarWash Admin";
              _logoUrl = centerDoc.data()?['logoUrl'];
            });
          }
        }
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDesktop = MediaQuery.of(context).size.width >= 768;
    return Scaffold(
      backgroundColor: const Color(0xFFF1F5F9),
      appBar: isDesktop ? null : AppBar(
        backgroundColor: Colors.white,
        title: Text(_displayName, style: const TextStyle(color: Colors.black)),
        iconTheme: const IconThemeData(color: Colors.black),
      ),
      drawer: isDesktop ? null : Drawer(child: _buildSidebar(context)),
      body: Row(
        children: [
          if (isDesktop) _buildSidebar(context),
          Expanded(child: widget.child),
        ],
      ),
    );
  }

  Widget _buildSidebar(BuildContext context) {
    return Container(
      width: 200,
      decoration: const BoxDecoration(
        color: Color(0xFFF8FAFC),
        border: Border(right: BorderSide(color: Color(0xFFE2E8F0))),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 24, 16, 28),
            child: Row(
              children: [
                if (_logoUrl != null && _logoUrl!.isNotEmpty)
                  CircleAvatar(radius: 12, backgroundImage: NetworkImage(_logoUrl!), backgroundColor: Colors.transparent)
                else
                  const Icon(Icons.waves, color: Color(0xFF38BDF8), size: 24),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    _displayName,
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.bold,
                      color: Color(0xFF0F172A),
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
          ),
          _buildNavItem(
            context,
            icon: Icons.dashboard_outlined,
            label: "Dashboard",
            route: '/admin/dashboard',
          ),
          _buildNavItem(
            context,
            icon: Icons.people_outline,
            label: "Manage Users",
            route: '/admin/users',
          ),
          _buildNavItem(
            context,
            icon: Icons.local_car_wash_outlined,
            label: "Manage Services",
            route: '/admin/services',
          ),
          _buildNavItem(
            context,
            icon: Icons.analytics_outlined,
            label: "View Analytics",
            route: '/admin/analytics',
          ),
          _buildNavItem(
            context,
            icon: Icons.monetization_on_outlined,
            label: "Financial Reports",
            route: '/admin/financial',
          ),
          _buildNavItem(
            context,
            icon: Icons.settings_outlined,
            label: "System Settings",
            route: '/admin/settings',
          ),
          const Spacer(),
          const Divider(height: 1, color: Color(0xFFE2E8F0)),
          const SizedBox(height: 8),
          _buildNavItem(
            context,
            icon: Icons.logout,
            label: "Log Out",
            route: '/logout',
            isBottomItem: true,
          ),
          const SizedBox(height: 16),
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
      padding: const EdgeInsets.symmetric(horizontal: 12.0, vertical: 3.0),
      child: InkWell(
        onTap: () => _navigate(context, route),
        borderRadius: BorderRadius.circular(6),
        child: Container(
          decoration: BoxDecoration(
            color: isActive ? const Color(0xFF38BDF8) : Colors.transparent,
            borderRadius: BorderRadius.circular(6),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          child: Row(
            children: [
              Icon(
                icon,
                size: 18,
                color: isActive ? Colors.white : const Color(0xFF475569),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  label,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: isActive ? FontWeight.w600 : FontWeight.w500,
                    color: isActive ? Colors.white : const Color(0xFF475569),
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _navigate(BuildContext context, String route) async {
    if (widget.currentRoute == route) return;
    if (route == '/logout') {
      await FirebaseAuth.instance.signOut();
      if (context.mounted) {
        Navigator.pushAndRemoveUntil(
          context,
          MaterialPageRoute(builder: (_) => const LoginScreen()),
          (route) => false,
        );
      }
      return;
    }
    Widget screen;
    switch (route) {
      case '/admin/dashboard':
        screen = const AdminDashboardScreen();
        break;
      case '/admin/users':
        screen = const ManageUsersScreen();
        break;
      case '/admin/services':
        screen = const ManageServicesScreen();
        break;
      case '/admin/analytics':
        screen = const AnalyticsScreen();
        break;
      case '/admin/financial':
        screen = const FinancialReportsScreen();
        break;
      case '/admin/settings':
        screen = const AdminSettingsScreen();
        break;
      default:
        return;
    }
    Navigator.pushReplacement(
      context,
      MaterialPageRoute(builder: (_) => screen),
    );
  }
}
