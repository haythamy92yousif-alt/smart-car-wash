import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../../widgets/admin_layout.dart';
import '../auth/login_screen.dart';
import 'users_screen.dart';
import 'services_screen.dart';
import 'analytics_screen.dart';
import 'financial_screen.dart';
import 'settings_screen.dart';

class AdminDashboardScreen extends StatefulWidget {
  const AdminDashboardScreen({super.key});

  @override
  State<AdminDashboardScreen> createState() => _AdminDashboardScreenState();
}

class _AdminDashboardScreenState extends State<AdminDashboardScreen> {
  final FirebaseFirestore _db = FirebaseFirestore.instance;
  final FirebaseAuth _auth = FirebaseAuth.instance;
  String? _adminCenterId;
  String? _userAvatarUrl;
  String _currency = "\$";

  int _totalUsers = 0;
  int _totalBookings = 0;
  int _totalServices = 0;
  double _totalRevenue = 0.0;
  bool _isLoading = true;

  String _selectedActivityFilter = 'ALL TIME';
  final List<String> _activityFilters = ['ALL TIME', 'TODAY', 'THIS WEEK', 'THIS MONTH'];

  String _selectedPaymentFilter = 'ALL PAYMENTS';
  final List<String> _paymentFilters = ['ALL PAYMENTS', 'CARD', 'CASH', 'PAYPAL'];

  @override
  void initState() {
    super.initState();
    _guardAccess();
  }

  // Runs before any data is loaded. Signs out and redirects if role does not match.
  Future<void> _guardAccess() async {
    final user = _auth.currentUser;
    if (user == null) {
      _redirectToLogin('Please log in to continue.');
      return;
    }
    final doc = await _db.collection('users').doc(user.uid).get();
    final role   = doc.data()?['role']   as String?;
    final status = doc.data()?['status'] as String?;
    if (role != 'admin') {
      await _auth.signOut();
      _redirectToLogin('Access denied. Administrator credentials required.');
      return;
    }
    if (status != 'active') {
      await _auth.signOut();
      _redirectToLogin('Your account has been deactivated. Contact support.');
      return;
    }
    _fetchAdminData();
  }

  void _redirectToLogin(String message) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      Navigator.pushAndRemoveUntil(
        context,
        MaterialPageRoute(builder: (_) => const LoginScreen()),
        (route) => false,
      );
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(message),
          backgroundColor: Colors.red,
          duration: const Duration(seconds: 4),
        ),
      );
    });
  }

  Future<void> _fetchAdminData() async {
    try {
      final user = _auth.currentUser;
      if (user != null) {
        final doc = await _db.collection('users').doc(user.uid).get();
        if (doc.exists && mounted) {
          final centerId = doc.data()?['centerId'];
          setState(() {
            _adminCenterId = centerId;
            _userAvatarUrl = doc.data()?['photoUrl'];
          });
          if (centerId != null) {
            final centerDoc = await _db.collection('car_wash_centers').doc(centerId).get();
            if (centerDoc.exists && mounted) {
              setState(() {
                _currency = centerDoc.data()?['baseCurrency'] ?? "\$";
              });
            }
            _fetchKPIs();
          }
        }
      }
    } catch (e) {
      print("User fetch error: $e");
    }
  }

  Future<void> _fetchKPIs() async {
    if (_adminCenterId == null) return;

    // 1. Fetch Users
    try {
      final staffQuery = await _db.collection('users').where('centerId', isEqualTo: _adminCenterId).where('role', whereIn: ['staff', 'customer']).get();
      _totalUsers = staffQuery.docs.length;
    } catch (e) {
      print("Error fetching users KPI: $e");
    }

    // 2. Fetch Bookings
    try {
      final bookingsQuery = await _db.collection('bookings').where('centerId', isEqualTo: _adminCenterId).get();
      _totalBookings = bookingsQuery.docs.length;
    } catch (e) {
      print("Error fetching bookings KPI: $e");
    }

    // 3. Fetch Services
    try {
      final servicesQuery = await _db.collection('services').where('centerId', isEqualTo: _adminCenterId).get();
      _totalServices = servicesQuery.docs.length;
    } catch (e) {
      print("Error fetching services KPI: $e");
    }

    // 4. Fetch Transactions
    try {
      final now = DateTime.now();
      final startOfDay = DateTime(now.year, now.month, now.day);
      final txQuery = await _db.collection('transactions').where('centerId', isEqualTo: _adminCenterId).get();

      double txSum = 0.0;
      for (var doc in txQuery.docs) {
        final data = doc.data();
        DateTime? date;
        if (data['transactionDate'] is Timestamp) {
          date = (data['transactionDate'] as Timestamp).toDate();
        } else if (data['transactionDate'] is String) {
          date = DateTime.tryParse(data['transactionDate']);
        }
        
        if (date != null && date.isAfter(startOfDay)) {
          txSum += (data['amount'] ?? 0.0).toDouble();
        }
      }
      _totalRevenue = txSum;
    } catch (e) {
      print("Error fetching transactions KPI: $e");
    }

    if (mounted) {
      setState(() {
        _isLoading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return AdminLayout(
      currentRoute: '/admin/dashboard',
      child: Column(
        children: [
          _buildTopBar(),
          Expanded(
            child: _isLoading 
              ? const Center(child: CircularProgressIndicator())
              : SingleChildScrollView(
                  padding: const EdgeInsets.all(32),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _buildHeader(),
                      const SizedBox(height: 28),
                      _buildKpiGrid(context),
                      const SizedBox(height: 28),
                      _buildRecentLogsCard(),
                    ],
                  ),
                ),
          ),
        ],
      ),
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
                  Text("Search database collections...", style: TextStyle(color: Color(0xFF94A3B8), fontSize: 13)),
                ],
              ),
            ),
          ),
          const SizedBox(width: 24),
          IconButton(icon: const Icon(Icons.notifications_none, color: Color(0xFF0F172A), size: 20), onPressed: () {}),
          IconButton(icon: const Icon(Icons.help_outline, color: Color(0xFF0F172A), size: 20), onPressed: () {}),
          const SizedBox(width: 8),
          Container(
            decoration: BoxDecoration(color: const Color(0xFFE2E8F0), borderRadius: BorderRadius.circular(20)),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  CircleAvatar(
                    radius: 14, 
                    backgroundColor: const Color(0xFF0F172A), 
                    backgroundImage: _userAvatarUrl != null && _userAvatarUrl!.isNotEmpty 
                        ? (_userAvatarUrl!.startsWith('data:') 
                            ? MemoryImage(base64Decode(_userAvatarUrl!.split(',').last)) as ImageProvider
                            : NetworkImage(_userAvatarUrl!))
                        : null,
                    child: _userAvatarUrl == null || _userAvatarUrl!.isEmpty ? const Icon(Icons.person, color: Colors.white, size: 16) : null,
                  ),
                  const SizedBox(width: 8),
                  const Text("Admin User", style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Color(0xFF0F172A))),
                ],
              ),
            ),
          ),
          const SizedBox(width: 8),
        ],
      ),
    );
  }

  Widget _buildHeader() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text("Admin Command Center", style: TextStyle(fontSize: 26, fontWeight: FontWeight.bold, color: Color(0xFF0F172A))),
        const SizedBox(height: 6),
        Row(
          children: [
            Container(width: 8, height: 8, decoration: const BoxDecoration(color: Color(0xFF10B981), shape: BoxShape.circle)),
            const SizedBox(width: 8),
            const Text("Firestore NoSQL Active Connection • Database in sync", style: TextStyle(fontSize: 13, color: Color(0xFF64748B))),
          ],
        ),
      ],
    );
  }

  Widget _buildKpiGrid(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        double width = constraints.maxWidth;
        int crossAxisCount = width > 1000 ? 4 : (width > 600 ? 2 : 1);
        double childAspectRatio = width > 1000 ? 1.4 : 1.6;

        return GridView.count(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          crossAxisCount: crossAxisCount,
          crossAxisSpacing: 16,
          mainAxisSpacing: 16,
          childAspectRatio: childAspectRatio,
          children: [
            _buildKpiCard(
              title: "TOTAL USERS (COLLECTION)",
              value: "$_totalUsers",
              icon: Icons.people_outline,
              trend: "Customers & Staff active",
              trendPositive: true,
              color: const Color(0xFF38BDF8),
            ),
            _buildKpiCard(
              title: "BOOKINGS (COLLECTION)",
              value: "$_totalBookings Live",
              icon: Icons.calendar_today_outlined,
              trend: "Pending/Confirmed washes",
              trendPositive: true,
              color: const Color(0xFF10B981),
            ),
            _buildKpiCard(
              title: "SERVICES ACTIVE",
              value: "$_totalServices Packages",
              icon: Icons.local_car_wash_outlined,
              trend: "basic_wash & premium categories",
              trendPositive: true,
              color: const Color(0xFFF59E0B),
            ),
            _buildKpiCard(
              title: "TODAY'S TRANSACTIONS",
              value: "$_currency${_totalRevenue.toStringAsFixed(2)}",
              icon: Icons.monetization_on_outlined,
              trend: "via Cash/Card/PayPal/Online",
              trendPositive: true,
              color: const Color(0xFF8B5CF6),
            ),
          ],
        );
      },
    );
  }

  Widget _buildKpiCard({required String title, required String value, required IconData icon, required String trend, required bool trendPositive, required Color color}) {
    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFE2E8F0)),
        boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.02), blurRadius: 10, offset: const Offset(0, 4))],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(title, style: const TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Color(0xFF64748B), letterSpacing: 0.8)),
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(color: color.withOpacity(0.1), borderRadius: BorderRadius.circular(8)),
                child: Icon(icon, color: color, size: 20),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(value, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold, color: Color(0xFF0F172A))),
          const SizedBox(height: 8),
          Row(
            children: [
              Icon(trendPositive ? Icons.check_circle_outline : Icons.error_outline, size: 14, color: trendPositive ? const Color(0xFF10B981) : const Color(0xFFEF4444)),
              const SizedBox(width: 4),
              Expanded(
                child: Text(trend, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w500, color: trendPositive ? const Color(0xFF10B981) : const Color(0xFFEF4444)), maxLines: 1, overflow: TextOverflow.ellipsis),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildRecentLogsCard() {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.all(24),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text("Recent System Activity", style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Color(0xFF0F172A))),
                Row(
                  children: [
                    PopupMenuButton<String>(
                      initialValue: _selectedPaymentFilter,
                      onSelected: (val) {
                        setState(() {
                          _selectedPaymentFilter = val;
                        });
                      },
                      child: Row(
                        children: [
                          const Icon(Icons.payment, size: 14, color: Color(0xFF38BDF8)),
                          const SizedBox(width: 4),
                          Text("$_selectedPaymentFilter  ▾", style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Color(0xFF38BDF8))),
                        ],
                      ),
                      itemBuilder: (context) {
                        return _paymentFilters.map((f) => PopupMenuItem(value: f, child: Text(f))).toList();
                      },
                    ),
                    const SizedBox(width: 16),
                    PopupMenuButton<String>(
                      initialValue: _selectedActivityFilter,
                      onSelected: (val) {
                        setState(() {
                          _selectedActivityFilter = val;
                        });
                      },
                      child: Row(
                        children: [
                          const Icon(Icons.access_time, size: 14, color: Color(0xFF38BDF8)),
                          const SizedBox(width: 4),
                          Text("$_selectedActivityFilter  ▾", style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Color(0xFF38BDF8))),
                        ],
                      ),
                      itemBuilder: (context) {
                        return _activityFilters.map((f) => PopupMenuItem(value: f, child: Text(f))).toList();
                      },
                    ),
                  ],
                ),
              ],
            ),
          ),
          const Divider(height: 1, color: Color(0xFFE2E8F0)),
          StreamBuilder<QuerySnapshot>(
            stream: _db.collection('bookings').where('centerId', isEqualTo: _adminCenterId).snapshots(),
            builder: (context, snapshot) {
              if (snapshot.hasError) return Padding(padding: const EdgeInsets.all(24), child: Text("Error: ${snapshot.error}", style: const TextStyle(color: Colors.red)));
              if (!snapshot.hasData) return const Padding(padding: EdgeInsets.all(24), child: CircularProgressIndicator());
              
              var docs = snapshot.data!.docs.toList();
              
              DateTime now = DateTime.now();
              DateTime? threshold;
              if (_selectedActivityFilter == 'TODAY') {
                threshold = DateTime(now.year, now.month, now.day);
              } else if (_selectedActivityFilter == 'THIS WEEK') {
                DateTime startOfWeek = now.subtract(Duration(days: now.weekday - 1));
                threshold = DateTime(startOfWeek.year, startOfWeek.month, startOfWeek.day);
              } else if (_selectedActivityFilter == 'THIS MONTH') {
                threshold = DateTime(now.year, now.month, 1);
              }

              if (threshold != null) {
                docs = docs.where((doc) {
                  final data = doc.data() as Map<String, dynamic>;
                  final dateRaw = data['bookingDate'];
                  if (dateRaw == null) return false;
                  DateTime? dt;
                  if (dateRaw is Timestamp) {
                    dt = dateRaw.toDate();
                  } else {
                    dt = DateTime.tryParse(dateRaw.toString());
                  }
                  if (dt == null) return false;
                  return !dt.isBefore(threshold!);
                }).toList();
              }

              if (_selectedPaymentFilter != 'ALL PAYMENTS') {
                docs = docs.where((doc) {
                  final data = doc.data() as Map<String, dynamic>;
                  final method = (data['paymentMethod'] ?? 'cash').toString().toLowerCase();
                  if (_selectedPaymentFilter == 'CARD' && method.contains('card')) return true;
                  if (_selectedPaymentFilter == 'PAYPAL' && method.contains('paypal')) return true;
                  if (_selectedPaymentFilter == 'CASH' && method.contains('cash')) return true;
                  if (method == _selectedPaymentFilter.toLowerCase()) return true;
                  return false;
                }).toList();
              }
              
              if (docs.isEmpty) return const Padding(padding: EdgeInsets.all(24), child: Text("No activity recorded in this period."));
              
              // Sort locally to avoid Firebase Composite Index requirement
              docs.sort((a, b) {
                final aData = a.data() as Map<String, dynamic>;
                final bData = b.data() as Map<String, dynamic>;
                
                String getSortDate(dynamic dateRaw) {
                  if (dateRaw == null) return '';
                  if (dateRaw is Timestamp) return dateRaw.toDate().toIso8601String();
                  return dateRaw.toString();
                }

                final aDate = getSortDate(aData['bookingDate']);
                final bDate = getSortDate(bData['bookingDate']);
                return bDate.compareTo(aDate);
              });
              
              docs = docs.take(6).toList();

              return Column(
                children: [
                  Container(
                    color: const Color(0xFFF8FAFC),
                    padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 10),
                    child: const Row(
                      children: [
                        Expanded(flex: 2, child: Text("DATE & TIME", style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Color(0xFF64748B), letterSpacing: 0.8))),
                        Expanded(flex: 2, child: Text("BOOKING ID", style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Color(0xFF64748B), letterSpacing: 0.8))),
                        Expanded(flex: 3, child: Text("SERVICE NAME", style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Color(0xFF64748B), letterSpacing: 0.8))),
                        Expanded(flex: 2, child: Text("PAYMENT", style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Color(0xFF64748B), letterSpacing: 0.8))),
                        Expanded(flex: 2, child: Align(alignment: Alignment.centerRight, child: Text("AMOUNT", style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Color(0xFF64748B), letterSpacing: 0.8)))),
                        Expanded(flex: 1, child: Align(alignment: Alignment.centerRight, child: Text("SYNC", style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Color(0xFF64748B), letterSpacing: 0.8)))),
                      ],
                    ),
                  ),
                  ListView.separated(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: docs.length,
                separatorBuilder: (context, index) => const Divider(height: 1, color: Color(0xFFF1F5F9)),
                itemBuilder: (context, index) {
                  final data = docs[index].data() as Map<String, dynamic>;
                  String displayTime = 'Unknown';
                  final dateRaw = data['bookingDate'];
                  if (dateRaw != null) {
                    if (dateRaw is Timestamp) {
                      final dt = dateRaw.toDate();
                      displayTime = "${dt.year}-${dt.month.toString().padLeft(2,'0')}-${dt.day.toString().padLeft(2,'0')} ${dt.hour.toString().padLeft(2,'0')}:${dt.minute.toString().padLeft(2,'0')}";
                    } else {
                      DateTime? dt = DateTime.tryParse(dateRaw.toString());
                      if (dt != null) {
                        displayTime = "${dt.year}-${dt.month.toString().padLeft(2,'0')}-${dt.day.toString().padLeft(2,'0')} ${dt.hour.toString().padLeft(2,'0')}:${dt.minute.toString().padLeft(2,'0')}";
                      } else {
                        displayTime = dateRaw.toString();
                      }
                    }
                  }

                  return Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
                    child: Row(
                      children: [
                        Expanded(flex: 2, child: Text(displayTime, style: const TextStyle(fontSize: 12, color: Color(0xFF64748B), fontFamily: 'monospace'))),
                        Expanded(
                          flex: 2,
                          child: SelectableText(
                            docs[index].id.substring(0, 8).toUpperCase(),
                            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Color(0xFF0F172A), fontFamily: 'monospace'),
                          ),
                        ),
                        Expanded(
                          flex: 3,
                          child: Text(
                            data['serviceName'] ?? 'Custom Wash',
                            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w500, color: Color(0xFF0F172A)),
                            maxLines: 1, overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        Expanded(
                          flex: 2,
                          child: Row(
                            children: [
                              Icon(
                                (data['paymentMethod'] ?? '').toString().toLowerCase().contains('card') ? Icons.credit_card : Icons.money,
                                size: 14,
                                color: const Color(0xFF94A3B8),
                              ),
                              const SizedBox(width: 4),
                              Text(
                                (data['paymentMethod'] ?? 'Cash').toString().toUpperCase(),
                                style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Color(0xFF64748B)),
                              ),
                            ],
                          ),
                        ),
                        Expanded(
                          flex: 2,
                          child: Align(
                            alignment: Alignment.centerRight,
                            child: Text(
                              "$_currency${(data['totalAmount'] ?? 0.0).toDouble().toStringAsFixed(2)}",
                              style: const TextStyle(fontSize: 13, color: Color(0xFF0F172A), fontWeight: FontWeight.bold),
                            ),
                          ),
                        ),
                        Expanded(
                          flex: 1,
                          child: Align(
                            alignment: Alignment.centerRight,
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                              decoration: BoxDecoration(color: const Color(0xFFDCFCE7), borderRadius: BorderRadius.circular(12)),
                              child: const Text("Synced", style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Color(0xFF166534))),
                            ),
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ],
              );
            }
          ),
        ],
      ),
    );
  }

}
