import 'package:flutter/material.dart';
import '../../widgets/moderator_layout.dart';
import 'bookings_monitor_screen.dart';
import 'centers_screen.dart';
import 'feedback_screen.dart';
import 'reports_screen.dart';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../auth/login_screen.dart';

class ModeratorDashboardScreen extends StatefulWidget {
  const ModeratorDashboardScreen({super.key});

  @override
  State<ModeratorDashboardScreen> createState() => _ModeratorDashboardScreenState();
}

class _ModeratorDashboardScreenState extends State<ModeratorDashboardScreen> {
  final FirebaseFirestore _db = FirebaseFirestore.instance;
  final FirebaseAuth _auth = FirebaseAuth.instance;

  String? _modName = "Moderator User";
  String? _profileImageUrl;

  @override
  void initState() {
    super.initState();
    _guardAccess();
  }

  Future<void> _guardAccess() async {
    final user = _auth.currentUser;
    if (user == null) {
      _redirectToLogin('Please log in to continue.');
      return;
    }
    final doc = await _db.collection('users').doc(user.uid).get();
    final role   = doc.data()?['role']   as String?;
    final status = doc.data()?['status'] as String?;
    if (role != 'moderator') {
      await _auth.signOut();
      _redirectToLogin('Access denied. Moderator credentials required.');
      return;
    }
    if (status != 'active') {
      await _auth.signOut();
      _redirectToLogin('Your account has been deactivated. Contact support.');
      return;
    }
    _fetchModData();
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
    return ModeratorLayout(
      currentRoute: '/mod/dashboard',
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(32),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildHeader(),
            const SizedBox(height: 28),
            _buildKpiGrid(),
            const SizedBox(height: 28),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(flex: 3, child: _buildRecentBookingsCard()),
                const SizedBox(width: 20),
                Expanded(flex: 2, child: _buildCenterStatusCard()),
              ],
            ),
            const SizedBox(height: 28),
            _buildQuickActionsGrid(context),
          ],
        ),
      ),
    );
  }


  Widget _buildHeader() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Moderator Dashboard',
          style: TextStyle(
            fontSize: 26,
            fontWeight: FontWeight.bold,
            color: Color(0xFF0F172A),
          ),
        ),
        const SizedBox(height: 6),
        Row(
          children: [
            Container(
              width: 8,
              height: 8,
              decoration: const BoxDecoration(
                color: Color(0xFF10B981),
                shape: BoxShape.circle,
              ),
            ),
            const SizedBox(width: 8),
            const Text(
              'Monitoring active • All systems operational',
              style: TextStyle(fontSize: 13, color: Color(0xFF64748B)),
            ),
            const SizedBox(width: 16),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
              decoration: BoxDecoration(
                color: const Color(0xFFEDE9FE),
                borderRadius: BorderRadius.circular(20),
              ),
              child: const Text(
                'MODERATOR ACCESS',
                style: TextStyle(
                  fontSize: 9,
                  fontWeight: FontWeight.bold,
                  color: Color(0xFF6366F1),
                  letterSpacing: 1.0,
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildKpiGrid() {
    return StreamBuilder<QuerySnapshot>(
      stream: _db.collection('bookings').snapshots(),
      builder: (context, bookingsSnapshot) {
        return StreamBuilder<QuerySnapshot>(
          stream: _db.collection('car_wash_centers').snapshots(),
          builder: (context, centersSnapshot) {
            return StreamBuilder<QuerySnapshot>(
              stream: _db.collection('feedbacks').snapshots(),
              builder: (context, feedbacksSnapshot) {
                
                int activeBookings = 0;
                if (bookingsSnapshot.hasData) {
                  activeBookings = bookingsSnapshot.data!.docs.where((doc) {
                    final data = doc.data() as Map<String, dynamic>;
                    return data['status'] == 'in_progress' || data['status'] == 'queued';
                  }).length;
                }

                int totalCenters = 0;
                int onlineCenters = 0;
                if (centersSnapshot.hasData) {
                  totalCenters = centersSnapshot.data!.docs.length;
                  onlineCenters = centersSnapshot.data!.docs.where((doc) {
                    final data = doc.data() as Map<String, dynamic>;
                    return data['centerStatus'] != 'Maintenance';
                  }).length;
                }

                int pendingFeedback = 0;
                double avgRating = 0.0;
                if (feedbacksSnapshot.hasData) {
                  var docs = feedbacksSnapshot.data!.docs;
                  pendingFeedback = docs.where((doc) {
                    final data = doc.data() as Map<String, dynamic>;
                    return data['status'] == 'pending';
                  }).length;
                  
                  if (docs.isNotEmpty) {
                    double totalRating = 0;
                    int ratedCount = 0;
                    for (var doc in docs) {
                      final data = doc.data() as Map<String, dynamic>;
                      if (data['rating'] != null) {
                        totalRating += (data['rating'] as num).toDouble();
                        ratedCount++;
                      }
                    }
                    if (ratedCount > 0) avgRating = totalRating / ratedCount;
                  }
                }

                final kpis = [
                  {
                    'title': 'ACTIVE BOOKINGS',
                    'value': activeBookings.toString(),
                    'sub': 'In progress/queued',
                    'icon': Icons.calendar_today_outlined,
                    'color': const Color(0xFF6366F1),
                    'trend': 'Live',
                    'positive': true,
                  },
                  {
                    'title': 'WASH CENTERS',
                    'value': totalCenters.toString(),
                    'sub': '$onlineCenters online',
                    'icon': Icons.store_outlined,
                    'color': const Color(0xFF0EA5E9),
                    'trend': 'Active',
                    'positive': true,
                  },
                  {
                    'title': 'PENDING FEEDBACK',
                    'value': pendingFeedback.toString(),
                    'sub': 'Awaiting review',
                    'icon': Icons.rate_review_outlined,
                    'color': const Color(0xFFF59E0B),
                    'trend': 'Review',
                    'positive': pendingFeedback == 0,
                  },
                  {
                    'title': 'AVG RATING',
                    'value': '${avgRating.toStringAsFixed(1)}★',
                    'sub': 'Across all centers',
                    'icon': Icons.star_outline,
                    'color': const Color(0xFF10B981),
                    'trend': 'Global',
                    'positive': avgRating >= 4.0,
                  },
                ];


    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 4,
        crossAxisSpacing: 16,
        mainAxisSpacing: 16,
        mainAxisExtent: 130,
      ),
      itemCount: kpis.length,
      itemBuilder: (context, i) {
        final k = kpis[i];
        final color = k['color'] as Color;
        return Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: const Color(0xFFE2E8F0)),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(0.02),
                blurRadius: 10,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    k['title'] as String,
                    style: const TextStyle(
                      fontSize: 9,
                      fontWeight: FontWeight.bold,
                      color: Color(0xFF64748B),
                      letterSpacing: 0.8,
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.all(7),
                    decoration: BoxDecoration(
                      color: color.withOpacity(0.1),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Icon(k['icon'] as IconData,
                        color: color, size: 18),
                  ),
                ],
              ),
              Text(
                k['value'] as String,
                style: const TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.bold,
                  color: Color(0xFF0F172A),
                ),
              ),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    k['sub'] as String,
                    style: const TextStyle(
                        fontSize: 10, color: Color(0xFF94A3B8)),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 6, vertical: 2),
                    decoration: BoxDecoration(
                      color: (k['positive'] as bool)
                          ? const Color(0xFFDCFCE7)
                          : const Color(0xFFFEE2E2),
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: Text(
                      k['trend'] as String,
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.bold,
                        color: (k['positive'] as bool)
                            ? const Color(0xFF166534)
                            : const Color(0xFF991B1B),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        );
      },
    );
              }
            );
          }
        );
      }
    );
  }

  Widget _buildRecentBookingsCard() {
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
            padding: const EdgeInsets.all(20),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text(
                  'Recent Bookings',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.bold,
                    color: Color(0xFF0F172A),
                  ),
                ),
                TextButton(
                  onPressed: () {},
                  child: const Text(
                    'View All',
                    style: TextStyle(
                        fontSize: 12,
                        color: Color(0xFF6366F1),
                        fontWeight: FontWeight.w600),
                  ),
                ),
              ],
            ),
          ),
          const Divider(height: 1, color: Color(0xFFE2E8F0)),
          // Header
          Container(
            color: const Color(0xFFF8FAFC),
            padding:
                const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
            child: const Row(
              children: [
                Expanded(
                  flex: 2,
                  child: Text('BOOKING',
                      style: TextStyle(
                          fontSize: 9,
                          fontWeight: FontWeight.bold,
                          color: Color(0xFF64748B),
                          letterSpacing: 0.8)),
                ),
                Expanded(
                  flex: 3,
                  child: Text('CUSTOMER / VEHICLE',
                      style: TextStyle(
                          fontSize: 9,
                          fontWeight: FontWeight.bold,
                          color: Color(0xFF64748B),
                          letterSpacing: 0.8)),
                ),
                Expanded(
                  flex: 2,
                  child: Text('CENTER',
                      style: TextStyle(
                          fontSize: 9,
                          fontWeight: FontWeight.bold,
                          color: Color(0xFF64748B),
                          letterSpacing: 0.8)),
                ),
                Expanded(
                  flex: 2,
                  child: Text('STATUS',
                      style: TextStyle(
                          fontSize: 9,
                          fontWeight: FontWeight.bold,
                          color: Color(0xFF64748B),
                          letterSpacing: 0.8)),
                ),
              ],
            ),
          ),
          StreamBuilder<QuerySnapshot>(
            stream: _db.collection('bookings').orderBy('createdAt', descending: true).limit(5).snapshots(),
            builder: (context, snapshot) {
              if (!snapshot.hasData) {
                return const Padding(
                  padding: EdgeInsets.all(32),
                  child: Center(child: CircularProgressIndicator()),
                );
              }
              final bookings = snapshot.data!.docs;
              if (bookings.isEmpty) {
                return const Padding(
                  padding: EdgeInsets.all(32),
                  child: Center(child: Text("No recent bookings found.", style: TextStyle(color: Color(0xFF64748B)))),
                );
              }

              return ListView.separated(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: bookings.length,
                separatorBuilder: (_, __) => const Divider(height: 1, color: Color(0xFFF1F5F9)),
                itemBuilder: (context, index) {
                  final b = bookings[index].data() as Map<String, dynamic>;
                  final String bId = bookings[index].id.substring(0, 5).toUpperCase();
                  final String idDisplay = '#B-$bId';
                  final String customer = b['customerName'] ?? 'Walk-in';
                  final String vehicle = b['vehicleName'] ?? 'Standard Vehicle';
                  final String service = b['serviceName'] ?? 'Wash Service';
                  final String centerName = 'Wash Center'; // Without center relation populated, we just show generic
                  final String status = b['status'] ?? 'pending';

                  Color statusColor;
                  Color statusBg;
                  switch (status.toLowerCase()) {
                    case 'completed':
                      statusColor = const Color(0xFF166534);
                      statusBg = const Color(0xFFDCFCE7);
                      break;
                    case 'in_progress':
                    case 'active':
                      statusColor = const Color(0xFF0EA5E9);
                      statusBg = const Color(0xFFE0F2FE);
                      break;
                    case 'cancelled':
                      statusColor = const Color(0xFF991B1B);
                      statusBg = const Color(0xFFFEE2E2);
                      break;
                    default:
                      statusColor = const Color(0xFFD97706);
                      statusBg = const Color(0xFFFEF3C7);
                      break;
                  }

                  return Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
                    child: Row(
                      children: [
                        Expanded(
                          flex: 2,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(idDisplay,
                                  style: const TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.bold,
                                      color: Color(0xFF0F172A))),
                          Text(service,
                                  style: const TextStyle(
                                      fontSize: 11,
                                      color: Color(0xFF94A3B8))),
                            ],
                          ),
                        ),
                        Expanded(
                          flex: 3,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(customer,
                                  style: const TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w500,
                                      color: Color(0xFF334155))),
                              Text(vehicle,
                                  style: const TextStyle(
                                      fontSize: 11,
                                      color: Color(0xFF94A3B8))),
                            ],
                          ),
                        ),
                        Expanded(
                          flex: 2,
                          child: FutureBuilder<DocumentSnapshot>(
                            future: b['centerId'] != null ? _db.collection('car_wash_centers').doc(b['centerId']).get() : null,
                            builder: (context, centerSnap) {
                              String cName = centerName;
                              if (centerSnap.hasData && centerSnap.data!.exists) {
                                final Map<String, dynamic>? data = centerSnap.data!.data() as Map<String, dynamic>?;
                                if (data != null && data.containsKey('centerName')) {
                                  cName = data['centerName'] ?? cName;
                                }
                              }
                              return Text(cName,
                                style: const TextStyle(
                                    fontSize: 12,
                                    color: Color(0xFF475569)));
                            }
                          ),
                        ),
                        Expanded(
                          flex: 2,
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                            decoration: BoxDecoration(
                              color: statusBg,
                              borderRadius: BorderRadius.circular(20),
                            ),
                            child: Text(
                              status.toUpperCase(),
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.bold,
                                color: statusColor,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  );
                },
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _buildCenterStatusCard() {
    return StreamBuilder<QuerySnapshot>(
      stream: _db.collection('car_wash_centers').snapshots(),
      builder: (context, snapshot) {
        if (!snapshot.hasData) {
          return Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(12), border: Border.all(color: const Color(0xFFE2E8F0))),
            child: const Center(child: CircularProgressIndicator()),
          );
        }
        
        final centers = snapshot.data!.docs.map((doc) => doc.data() as Map<String, dynamic>).toList();

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Center Status',
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.bold,
              color: Color(0xFF0F172A),
            ),
          ),
          const SizedBox(height: 4),
          const Text(
            'Real-time bay load monitoring',
            style: TextStyle(fontSize: 11, color: Color(0xFF94A3B8)),
          ),
          const SizedBox(height: 16),
          ...centers.map((c) {
            final isOnline = c['centerStatus'] != 'Maintenance';
            final capacity = (c['totalBays'] ?? 6) as int;
            final active = (c['activeBays'] ?? 0) as int;
            final load = capacity > 0 ? (active / capacity) : 0.0;
            Color loadColor = load > 0.8
                ? const Color(0xFFEF4444)
                : load > 0.5
                    ? const Color(0xFFF59E0B)
                    : const Color(0xFF10B981);

            return Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Row(
                        children: [
                          Container(
                            width: 6,
                            height: 6,
                            decoration: BoxDecoration(
                              color: isOnline
                                  ? const Color(0xFF10B981)
                                  : const Color(0xFFF59E0B),
                              shape: BoxShape.circle,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            (c['centerName'] as String?) ?? 'Unknown Center',
                            style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w500,
                                color: Color(0xFF334155)),
                          ),
                        ],
                      ),
                      Text(
                        isOnline
                            ? '$active/$capacity bays'
                            : 'Maintenance',
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.bold,
                          color: isOnline
                              ? const Color(0xFF64748B)
                              : const Color(0xFFD97706),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Stack(
                    children: [
                      Container(
                        height: 4,
                        width: double.infinity,
                        decoration: BoxDecoration(
                          color: const Color(0xFFE2E8F0),
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                      FractionallySizedBox(
                        widthFactor: load,
                        child: Container(
                          height: 4,
                          decoration: BoxDecoration(
                            color: loadColor,
                            borderRadius: BorderRadius.circular(2),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            );
          }),
        ],
      ),
    );
      },
    );
  }

  Widget _buildQuickActionsGrid(BuildContext context) {
    final actions = [
      {
        'title': 'Monitor Bookings',
        'desc': 'Track live & upcoming wash sessions',
        'icon': Icons.calendar_month_outlined,
        'color': const Color(0xFF6366F1),
        'screen': const BookingsMonitorScreen(),
      },
      {
        'title': 'Manage Centers',
        'desc': 'Update center info & bay status',
        'icon': Icons.store_outlined,
        'color': const Color(0xFF0EA5E9),
        'screen': const CentersScreen(),
      },
      {
        'title': 'Customer Feedback',
        'desc': 'Review & respond to ratings',
        'icon': Icons.rate_review_outlined,
        'color': const Color(0xFFF59E0B),
        'screen': const FeedbackScreen(),
      },
      {
        'title': 'Generate Reports',
        'desc': 'Export performance & booking data',
        'icon': Icons.bar_chart_outlined,
        'color': const Color(0xFF10B981),
        'screen': const ReportsScreen(),
      },
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Quick Actions',
          style: TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.bold,
            color: Color(0xFF0F172A),
          ),
        ),
        const SizedBox(height: 16),
        GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: actions.length,
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 4,
            crossAxisSpacing: 16,
            mainAxisSpacing: 16,
            mainAxisExtent: 90,
          ),
          itemBuilder: (context, index) {
            final act = actions[index];
            final color = act['color'] as Color;
            return InkWell(
              onTap: () {
                Navigator.pushReplacement(
                  context,
                  MaterialPageRoute(
                    builder: (_) => act['screen'] as Widget,
                  ),
                );
              },
              borderRadius: BorderRadius.circular(10),
              child: Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: const Color(0xFFE2E8F0)),
                ),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(9),
                      decoration: BoxDecoration(
                        color: color.withOpacity(0.1),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child:
                          Icon(act['icon'] as IconData, color: color, size: 20),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text(act['title'] as String,
                              style: const TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.bold,
                                  color: Color(0xFF0F172A))),
                          const SizedBox(height: 3),
                          Text(act['desc'] as String,
                              style: const TextStyle(
                                  fontSize: 10, color: Color(0xFF94A3B8)),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis),
                        ],
                      ),
                    ),
                    const Icon(Icons.arrow_forward_ios,
                        size: 11, color: Color(0xFFCBD5E1)),
                  ],
                ),
              ),
            );
          },
        ),
      ],
    );
  }
}
