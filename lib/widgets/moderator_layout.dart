import 'package:flutter/material.dart';
import '../screens/moderator/moderator_dashboard_screen.dart';
import '../screens/moderator/bookings_monitor_screen.dart';
import '../screens/moderator/centers_screen.dart';
import '../screens/moderator/feedback_screen.dart';
import '../screens/moderator/reports_screen.dart';
import '../screens/moderator/audit_log_screen.dart';
import '../screens/moderator/moderator_settings_screen.dart';
import '../screens/auth/login_screen.dart';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

class ModeratorLayout extends StatefulWidget {
  final Widget child;
  final String currentRoute;

  const ModeratorLayout({
    super.key,
    required this.child,
    required this.currentRoute,
  });

  @override
  State<ModeratorLayout> createState() => _ModeratorLayoutState();
}

class _ModeratorLayoutState extends State<ModeratorLayout> {
  final FirebaseFirestore _db = FirebaseFirestore.instance;
  final FirebaseAuth _auth = FirebaseAuth.instance;

  String? _modName = "Moderator User";
  String? _profileImageUrl;

  @override
  void initState() {
    super.initState();
    _fetchModData();
  }

  Future<void> _fetchModData() async {
    final user = _auth.currentUser;
    if (user != null) {
      final doc = await _db.collection('users').doc(user.uid).get();
      if (doc.exists && mounted) {
        setState(() {
          _modName = doc.data()!['name'] ?? doc.data()!['fullName'] ?? "Moderator User";
          _profileImageUrl = doc.data()!['profileImageUrl'];
        });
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
        title: const Text("Moderator", style: TextStyle(color: Colors.black)),
        iconTheme: const IconThemeData(color: Colors.black),
      ),
      drawer: isDesktop ? null : Drawer(child: _buildSidebar(context)),
      body: Row(
        children: [
          if (isDesktop) _buildSidebar(context),
          Expanded(
            child: Column(
              children: [
                _buildTopBar(),
                Expanded(child: widget.child),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSidebar(BuildContext context) {
    return Container(
      width: 220,
      decoration: const BoxDecoration(
        color: Color(0xFF0F172A),
        boxShadow: [
          BoxShadow(
            color: Color(0x22000000),
            blurRadius: 16,
            offset: Offset(2, 0),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Logo / Brand
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 28, 20, 24),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: const Color(0xFF6366F1).withOpacity(0.2),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: const Icon(
                    Icons.shield_outlined,
                    color: Color(0xFF818CF8),
                    size: 22,
                  ),
                ),
                const SizedBox(width: 10),
                const Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'CarWash',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.bold,
                        color: Colors.white,
                      ),
                    ),
                    Text(
                      'MODERATOR',
                      style: TextStyle(
                        fontSize: 9,
                        fontWeight: FontWeight.bold,
                        color: Color(0xFF818CF8),
                        letterSpacing: 1.5,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 20),
            child: Divider(height: 1, color: Color(0xFF1E293B)),
          ),
          const SizedBox(height: 16),
          _buildNavItem(
            context,
            icon: Icons.dashboard_outlined,
            label: 'Dashboard',
            route: '/mod/dashboard',
          ),
          _buildNavItem(
            context,
            icon: Icons.calendar_month_outlined,
            label: 'Monitor Bookings',
            route: '/mod/bookings',
          ),
          _buildNavItem(
            context,
            icon: Icons.local_car_wash_outlined,
            label: 'Manage Centers',
            route: '/mod/centers',
          ),
          _buildNavItem(
            context,
            icon: Icons.rate_review_outlined,
            label: 'Customer Feedback',
            route: '/mod/feedback',
          ),
          _buildNavItem(
            context,
            icon: Icons.bar_chart_outlined,
            label: 'Generate Reports',
            route: '/mod/reports',
          ),
          _buildNavItem(
            context,
            icon: Icons.history,
            label: 'Audit Log',
            route: '/mod/audit-log',
          ),
          _buildNavItem(
            context,
            icon: Icons.settings_outlined,
            label: 'Settings',
            route: '/mod/settings',
          ),
          const Spacer(),
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 20),
            child: Divider(height: 1, color: Color(0xFF1E293B)),
          ),
          const SizedBox(height: 8),
          _buildNavItem(
            context,
            icon: Icons.logout,
            label: 'Log Out',
            route: '/logout',
            isBottomItem: true,
          ),
          const SizedBox(height: 20),
          // Moderator profile chip
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: const Color(0xFF1E293B),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Row(
                children: [
                  CircleAvatar(
                    radius: 16,
                    backgroundColor: const Color(0xFF6366F1),
                    backgroundImage: _profileImageUrl != null && _profileImageUrl!.isNotEmpty ? NetworkImage(_profileImageUrl!) : null,
                    child: _profileImageUrl == null || _profileImageUrl!.isEmpty ? const Icon(Icons.person, color: Colors.white, size: 16) : null,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _modName ?? 'Moderator User',
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: Colors.white,
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                        const Text(
                          'Moderator',
                          style: TextStyle(
                            fontSize: 10,
                            color: Color(0xFF94A3B8),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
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
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
      child: InkWell(
        onTap: () => _navigate(context, route),
        borderRadius: BorderRadius.circular(8),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
          decoration: BoxDecoration(
            color: isActive ? const Color(0xFF6366F1) : Colors.transparent,
            borderRadius: BorderRadius.circular(8),
          ),
          child: Row(
            children: [
              Icon(
                icon,
                size: 18,
                color: isActive
                    ? Colors.white
                    : isBottomItem
                        ? const Color(0xFFEF4444)
                        : const Color(0xFF94A3B8),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  label,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight:
                        isActive ? FontWeight.w600 : FontWeight.w500,
                    color: isActive
                        ? Colors.white
                        : isBottomItem
                            ? const Color(0xFFEF4444)
                            : const Color(0xFF94A3B8),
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
      case '/mod/dashboard':
        screen = const ModeratorDashboardScreen();
        break;
      case '/mod/bookings':
        screen = const BookingsMonitorScreen();
        break;
      case '/mod/centers':
        screen = const CentersScreen();
        break;
      case '/mod/feedback':
        screen = const FeedbackScreen();
        break;
      case '/mod/reports':
        screen = const ReportsScreen();
        break;
      case '/mod/audit-log':
        screen = const AuditLogScreen();
        break;
      case '/mod/settings':
        screen = const ModeratorSettingsScreen();
        break;
      default:
        return;
    }
    Navigator.pushReplacement(
      context,
      MaterialPageRoute(builder: (_) => screen),
    );
  }

  Widget _buildTopBar() {
    return Container(
      height: 56,
      color: Colors.white,
      padding: const EdgeInsets.symmetric(horizontal: 24),
      child: Row(
        children: [
          Expanded(
            child: Container(
              height: 36,
              decoration: BoxDecoration(
                color: const Color(0xFFF1F5F9),
                borderRadius: BorderRadius.circular(6),
                border: Border.all(color: const Color(0xFFE2E8F0)),
              ),
              child: const Row(
                children: [
                  SizedBox(width: 12),
                  Icon(Icons.search, size: 16, color: Color(0xFF94A3B8)),
                  SizedBox(width: 8),
                  Text(
                    'Search bookings, centers, feedback...',
                    style: TextStyle(color: Color(0xFF94A3B8), fontSize: 13),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(width: 24),
          Stack(
            children: [
              IconButton(
                icon: const Icon(
                  Icons.notifications_none,
                  color: Color(0xFF0F172A),
                  size: 20,
                ),
                onPressed: () {},
              ),
              Positioned(
                right: 8,
                top: 8,
                child: Container(
                  width: 8,
                  height: 8,
                  decoration: const BoxDecoration(
                    color: Color(0xFF6366F1),
                    shape: BoxShape.circle,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(width: 4),
          Container(
            padding:
                const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: BoxDecoration(
              color: const Color(0xFFF1F5F9),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: const Color(0xFFE2E8F0)),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                CircleAvatar(
                  radius: 13,
                  backgroundColor: const Color(0xFF6366F1),
                  backgroundImage: _profileImageUrl != null && _profileImageUrl!.isNotEmpty ? NetworkImage(_profileImageUrl!) : null,
                  child: _profileImageUrl == null || _profileImageUrl!.isEmpty ? const Icon(Icons.shield, color: Colors.white, size: 14) : null,
                ),
                const SizedBox(width: 8),
                Text(
                  _modName ?? 'Moderator',
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: Color(0xFF0F172A),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
        ],
      ),
    );
  }
}
