import 'dart:convert';
import 'package:flutter/material.dart';
import '../../widgets/dashboard_layout.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../auth/login_screen.dart';
import '../../widgets/top_profile_bar.dart';
import 'book_service_screen.dart';
import 'my_vehicles_screen.dart';
import 'billing_screen.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'dart:io' show Platform;

class DashboardScreen extends StatefulWidget {
  const DashboardScreen({super.key});

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  final FirebaseFirestore _db = FirebaseFirestore.instance;
  final FirebaseAuth _auth = FirebaseAuth.instance;

  String _userName = "User";
  List<Map<String, dynamic>> _recentActivity = [];
  Map<String, dynamic>? _upcomingWash;
  bool _isLoading = true;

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
    if (role != 'customer') {
      await _auth.signOut();
      _redirectToLogin('Access denied.');
      return;
    }
    if (status != 'active') {
      await _auth.signOut();
      _redirectToLogin('Your account has been deactivated. Contact support.');
      return;
    }
    _fetchDashboardData();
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

  Future<void> _fetchDashboardData() async {
    final user = _auth.currentUser;
    if (user != null) {
      try {
        final doc = await _db.collection('users').doc(user.uid).get();
        if (doc.exists && mounted) {
          setState(() {
            _userName = doc.data()?['fullName']?.split(' ')[0] ?? "User";
          });
        }

        final bookingsQuery = await _db.collection('bookings')
            .where('customerId', isEqualTo: user.uid)
            .get();

        List<Map<String, dynamic>> activities = [];
        Map<String, dynamic>? upcoming;

        var docs = bookingsQuery.docs.toList();
        docs.sort((a, b) {
          final dateA = a.data()['bookingDate']?.toString() ?? '';
          final dateB = b.data()['bookingDate']?.toString() ?? '';
          return dateB.compareTo(dateA);
        });

        for (var doc in docs) {
          var data = Map<String, dynamic>.from(doc.data());
          data['id'] = doc.id;
          activities.add(data);

          final status = (data['status'] ?? '').toString().toLowerCase();
          
          if (status == 'pending' || status == 'queued' || status == 'in_progress') {
            if (upcoming == null) {
              upcoming = data;
            } else {
              DateTime? currentUpcomingDate;
              DateTime? bDate;
              
              if (upcoming['bookingDate'] != null) currentUpcomingDate = DateTime.tryParse(upcoming['bookingDate'].toString());
              if (data['bookingDate'] != null) bDate = DateTime.tryParse(data['bookingDate'].toString());
              
              if (currentUpcomingDate != null && bDate != null && bDate.isBefore(currentUpcomingDate)) {
                upcoming = data;
              }
            }
          }
        }

        try {
          final vehiclesQuery = await _db.collection('vehicles').where('ownerId', isEqualTo: user.uid).get();
          final Map<String, String> vehiclePhotos = {};
          for (var v in vehiclesQuery.docs) {
            final data = v.data();
            if (data['vehicleName'] != null && data['photoUrl'] != null) {
              vehiclePhotos[data['vehicleName']] = data['photoUrl'];
            }
          }

          if (upcoming != null && upcoming['vehicleName'] != null) {
            final name = upcoming['vehicleName'];
            if (vehiclePhotos.containsKey(name)) {
              upcoming['vehiclePhotoUrl'] = vehiclePhotos[name];
            }
          }
        } catch (vehicleErr) {
          debugPrint("Error fetching vehicle photos: $vehicleErr");
        }

        if (mounted) {
          setState(() {
            _recentActivity = activities.take(5).toList();
            _upcomingWash = upcoming;
          });
        }
      } catch (e) {
        debugPrint("Error fetching dashboard: $e");
      } finally {
        if (mounted) {
          setState(() {
            _isLoading = false;
          });
        }
      }
    } else {
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
      }
    }
  }

  String _getUpcomingWashDay() {
    if (_upcomingWash == null) return "";
    DateTime? bDate;
    final bDateRaw = _upcomingWash!['bookingDate'];
    if (bDateRaw != null) {
      if (bDateRaw is Timestamp) {
        bDate = bDateRaw.toDate();
      } else {
        bDate = DateTime.tryParse(bDateRaw.toString());
      }
    }
    if (bDate != null) {
      const days = ["Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday", "Sunday"];
      return days[bDate.weekday - 1];
    }
    return "soon";
  }

  Future<void> _openMaps() async {
    final user = _auth.currentUser;
    if (user == null) return;
    
    final userDoc = await _db.collection('users').doc(user.uid).get();
    final centerId = userDoc.data()?['centerId'];
    
    DocumentSnapshot? centerDoc;
    if (centerId != null && centerId.toString().isNotEmpty) {
      centerDoc = await _db.collection('car_wash_centers').doc(centerId).get();
    } else {
      final centers = await _db.collection('car_wash_centers').limit(1).get();
      if (centers.docs.isNotEmpty) {
        centerDoc = centers.docs.first;
      }
    }
    
    if (centerDoc != null && centerDoc.exists) {
      final data = centerDoc.data() as Map<String, dynamic>?;
      final location = data?['address'] as String?;
      if (location != null && location.isNotEmpty) {
        Uri url;
        if (kIsWeb) {
          url = Uri.parse('https://www.google.com/maps/search/?api=1&query=${Uri.encodeComponent(location)}');
        } else if (Platform.isAndroid) {
          url = Uri.parse('geo:0,0?q=${Uri.encodeComponent(location)}');
        } else if (Platform.isIOS) {
          url = Uri.parse('http://maps.apple.com/?q=${Uri.encodeComponent(location)}');
        } else {
          url = Uri.parse('https://www.google.com/maps/search/?api=1&query=${Uri.encodeComponent(location)}');
        }

        try {
          await launchUrl(url, mode: LaunchMode.externalApplication);
        } catch (e) {
          try {
            final fallbackUrl = Uri.parse('https://www.google.com/maps/search/?api=1&query=${Uri.encodeComponent(location)}');
            await launchUrl(fallbackUrl, mode: LaunchMode.platformDefault);
          } catch (e2) {
            if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Could not open Maps on this device.")));
          }
        }
      } else {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Location not set by admin.")));
      }
    } else {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Center information not found.")));
    }
  }

  ImageProvider? _getVehicleImage(String? urlOrBase64) {
    if (urlOrBase64 == null || urlOrBase64.isEmpty) return null;
    
    if (urlOrBase64.startsWith('data:')) {
      try {
        final base64Part = urlOrBase64.split(',').last;
        return MemoryImage(base64Decode(base64Part));
      } catch (e) {
        debugPrint("Error decoding base64 vehicle image: $e");
        return null;
      }
    }
    
    if (!urlOrBase64.startsWith('http://') && !urlOrBase64.startsWith('https://')) {
      try {
        final cleaned = urlOrBase64.replaceAll(RegExp(r'\s+'), '');
        return MemoryImage(base64Decode(cleaned));
      } catch (_) {}
    }
    
    return NetworkImage(urlOrBase64);
  }

  @override
  Widget build(BuildContext context) {
    final isDesktop = MediaQuery.of(context).size.width >= 768;
    
    return DashboardLayout(
      currentRoute: '/dashboard',
      child: Scaffold(
        backgroundColor: Colors.white,
        appBar: isDesktop ? AppBar(
          backgroundColor: Colors.white,
          elevation: 0,
          actions: const [TopProfileBar()],
        ) : null,
        body: _isLoading 
            ? const Center(child: CircularProgressIndicator(color: Color(0xFF38BDF8)))
            : SingleChildScrollView(
                padding: EdgeInsets.symmetric(
                  horizontal: isDesktop ? 48.0 : 16.0, 
                  vertical: 24.0
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      "Welcome back, $_userName!",
                      style: GoogleFonts.inter(
                        fontSize: 28,
                        fontWeight: FontWeight.bold,
                        color: const Color(0xFF0F172A),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      _upcomingWash != null 
                          ? "Your ${_upcomingWash!['vehicleName'] ?? 'vehicle'} is due for its next session this ${_getUpcomingWashDay()}."
                          : "You're all set! No upcoming washes scheduled.",
                      style: GoogleFonts.inter(fontSize: 14, color: const Color(0xFF64748B)),
                    ),
                    const SizedBox(height: 32),
                    _buildUpcomingWashCard(isDesktop),
                    const SizedBox(height: 32),
                    _buildRecentActivitySection(isDesktop),
                    const SizedBox(height: 48), // Bottom padding
                  ],
                ),
              ),
      ),
    );
  }

  Widget _buildUpcomingWashCard(bool isDesktop) {
    if (_upcomingWash == null) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.all(24),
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
          children: [
            const Icon(Icons.calendar_today_outlined, size: 48, color: Color(0xFFCBD5E1)),
            const SizedBox(height: 16),
            Text(
              "No Upcoming Sessions",
              style: GoogleFonts.inter(
                fontSize: 16,
                fontWeight: FontWeight.w600,
                color: const Color(0xFF475569),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              "Book a wash today to keep your car shining.",
              style: GoogleFonts.inter(
                fontSize: 14,
                color: const Color(0xFF94A3B8),
              ),
            ),
            const SizedBox(height: 16),
            ElevatedButton(
              onPressed: () {
                Navigator.pushReplacement(context, MaterialPageRoute(builder: (context) => const BookServiceScreen()));
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF38BDF8),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
              ),
              child: const Text("Book Now", style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
            ),
          ],
        ),
      );
    }

    DateTime? bDate;
    final bDateRaw = _upcomingWash!['bookingDate'];
    if (bDateRaw != null) {
      if (bDateRaw is Timestamp) {
        bDate = bDateRaw.toDate();
      } else {
        bDate = DateTime.tryParse(bDateRaw.toString());
      }
    }
    
    String formattedDate = "Upcoming";
    if (bDate != null) {
      const days = ["Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday", "Sunday"];
      const months = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"];
      final now = DateTime.now();
      final isToday = bDate.year == now.year && bDate.month == now.month && bDate.day == now.day;
      
      int hour = bDate.hour > 12 ? bDate.hour - 12 : (bDate.hour == 0 ? 12 : bDate.hour);
      String amPm = bDate.hour >= 12 ? "PM" : "AM";
      String timeStr = "$hour:${bDate.minute.toString().padLeft(2, '0')} $amPm";
      
      formattedDate = isToday 
          ? "Today at $timeStr" 
          : "${days[bDate.weekday - 1]}, ${months[bDate.month - 1]} ${bDate.day} at $timeStr";
    }

    final photoUrl = _upcomingWash!['vehiclePhotoUrl'] ?? _upcomingWash!['photoUrl'];

    return Container(
      width: double.infinity,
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
      child: Stack(
        children: [
          if (isDesktop)
            Positioned.fill(
              child: Align(
                alignment: Alignment.centerRight,
                child: Container(
                  width: 350,
                  decoration: BoxDecoration(
                    borderRadius: const BorderRadius.horizontal(
                      right: Radius.circular(11),
                    ),
                    color: const Color(0xFFF1F5F9),
                    image: photoUrl != null && _getVehicleImage(photoUrl) != null
                        ? DecorationImage(
                            image: _getVehicleImage(photoUrl)!,
                            fit: BoxFit.cover,
                          )
                        : null,
                  ),
                  child: Stack(
                    children: [
                      if (photoUrl == null || _getVehicleImage(photoUrl) == null)
                        const Positioned.fill(
                          child: Align(
                            alignment: Alignment.centerRight,
                            child: Padding(
                              padding: EdgeInsets.only(right: 64.0),
                              child: Icon(Icons.directions_car, size: 120, color: Color(0xFFCBD5E1)),
                            ),
                          ),
                        ),
                      Container(
                        decoration: const BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.centerLeft,
                            end: Alignment.centerRight,
                            colors: [
                              Colors.white,
                              Colors.transparent,
                            ],
                            stops: [0.0, 0.6],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          Padding(
            padding: const EdgeInsets.all(32.0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFFE0F2FE),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.calendar_month_outlined,
                        size: 14,
                        color: Color(0xFF0284C7),
                      ),
                      SizedBox(width: 6),
                      Text(
                        "UPCOMING WASH",
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.bold,
                          color: Color(0xFF0284C7),
                          letterSpacing: 1.0,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 20),
                Text(
                  _upcomingWash!['vehicleName'] ?? 'Tesla Model 3',
                  style: const TextStyle(
                    fontSize: 24,
                    fontWeight: FontWeight.bold,
                    color: Color(0xFF0F172A),
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  formattedDate,
                  style: const TextStyle(fontSize: 14, color: Color(0xFF64748B)),
                ),
                const SizedBox(height: 24),
                Wrap(
                  spacing: 12,
                  runSpacing: 12,
                  children: [
                    _buildInfoBox(
                      icon: Icons.water_drop_outlined,
                      label: "SERVICE",
                      value: _upcomingWash!['serviceName'] ?? 'Hydro-Cure Pro',
                    ),
                    _buildInfoBox(
                      icon: Icons.location_on_outlined,
                      label: "STATION",
                      value: _upcomingWash!['laneName'] ?? _upcomingWash!['stationName'] ?? 'Lane 04',
                    ),
                  ],
                ),
                const SizedBox(height: 32),
                if (isDesktop)
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      OutlinedButton(
                        onPressed: () {
                          Navigator.push(
                            context,
                            MaterialPageRoute(builder: (context) => BookServiceScreen(rescheduleBooking: _upcomingWash)),
                          );
                        },
                        style: OutlinedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 20),
                          side: const BorderSide(color: Color(0xFF0F172A), width: 2),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                        ),
                        child: const Text("RESCHEDULE", style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: Color(0xFF0F172A), letterSpacing: 1.0)),
                      ),
                      const SizedBox(width: 16),
                      ElevatedButton.icon(
                        onPressed: _openMaps,
                        style: ElevatedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 20),
                          backgroundColor: const Color(0xFF0F172A),
                          foregroundColor: Colors.white,
                          elevation: 6,
                          shadowColor: const Color(0xFF0F172A).withOpacity(0.4),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                        ),
                        icon: const Icon(Icons.directions, color: Colors.white, size: 18),
                        label: const Text("GET DIRECTIONS", style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: Colors.white, letterSpacing: 1.0)),
                      ),
                    ],
                  )
                else
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton(
                          onPressed: () {
                            Navigator.push(
                              context,
                              MaterialPageRoute(builder: (context) => BookServiceScreen(rescheduleBooking: _upcomingWash)),
                            );
                          },
                          style: OutlinedButton.styleFrom(
                            padding: const EdgeInsets.symmetric(vertical: 16),
                            side: const BorderSide(color: Color(0xFF0F172A), width: 2),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                          ),
                          child: const Text("RESCHEDULE", style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: Color(0xFF0F172A), letterSpacing: 1.0)),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: ElevatedButton.icon(
                          onPressed: _openMaps,
                          style: ElevatedButton.styleFrom(
                            padding: const EdgeInsets.symmetric(vertical: 16),
                            backgroundColor: const Color(0xFF0F172A),
                            foregroundColor: Colors.white,
                            elevation: 6,
                            shadowColor: const Color(0xFF0F172A).withOpacity(0.4),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                          ),
                          icon: const Icon(Icons.directions, color: Colors.white, size: 16),
                          label: const Text("DIRECTIONS", style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: Colors.white, letterSpacing: 1.0)),
                        ),
                      ),
                    ],
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildInfoBox({
    required IconData icon,
    required String label,
    required String value,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: const Color(0xFFF8FAFC),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 20, color: const Color(0xFF0284C7)),
          const SizedBox(width: 12),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                label,
                style: const TextStyle(
                  fontSize: 9,
                  fontWeight: FontWeight.bold,
                  color: Color(0xFF64748B),
                  letterSpacing: 0.5,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                value,
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: Color(0xFF0F172A),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }


  Widget _buildRecentActivitySection(bool isDesktop) {
    if (isDesktop) {
      return _buildRecentActivityTable();
    } else {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                "Recent Activity",
                style: GoogleFonts.inter(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                  color: const Color(0xFF0F172A),
                ),
              ),
              GestureDetector(
                onTap: () {
                  Navigator.push(context, MaterialPageRoute(builder: (context) => const MyVehiclesScreen()));
                },
                child: Text(
                  "View All",
                  style: GoogleFonts.inter(
                    fontSize: 14,
                    fontWeight: FontWeight.w500,
                    color: const Color(0xFF0284C7),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          if (_recentActivity.isEmpty)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(24),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0xFFE2E8F0)),
              ),
              child: const Center(child: Text("No recent activity.", style: TextStyle(color: Color(0xFF64748B)))),
            )
          else
            ListView.separated(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: _recentActivity.length,
              separatorBuilder: (context, index) => const SizedBox(height: 12),
              itemBuilder: (context, index) {
                final activity = _recentActivity[index];
                return _buildActivityTile(activity);
              },
            ),
        ],
      );
    }
  }

  Widget _buildRecentActivityTable() {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.all(24.0),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text(
                  "Recent Activity",
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                    color: Color(0xFF0F172A),
                  ),
                ),
                TextButton(
                  onPressed: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(builder: (context) => const MyVehiclesScreen()),
                    );
                  },
                  child: const Text(
                    "View All Sessions",
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: Color(0xFF0284C7),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const Divider(height: 1, color: Color(0xFFE2E8F0)),
          _buildTableHeader(),
          if (_recentActivity.isEmpty)
            const Padding(
              padding: EdgeInsets.all(24.0),
              child: Center(
                child: Text(
                  "No recent activity.",
                  style: TextStyle(color: Color(0xFF64748B), fontSize: 13),
                ),
              ),
            )
          else
            ..._recentActivity.map((activity) {
              DateTime? d;
              final bDateRaw = activity['bookingDate'];
              if (bDateRaw != null) {
                if (bDateRaw is Timestamp) {
                  d = bDateRaw.toDate();
                } else {
                  d = DateTime.tryParse(bDateRaw.toString());
                }
              }
              
              String formattedDate = "Unknown";
              if (d != null) {
                formattedDate = "${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}";
              }

              final amountVal = activity['totalAmount'] ?? activity['price'] ?? 0.0;
              final amountStr = "\$${double.tryParse(amountVal.toString())?.toStringAsFixed(2) ?? '0.00'}";
              final statusStr = (activity['status'] ?? 'COMPLETED').toString().toUpperCase();

              Color statusColor = const Color(0xFF166534);
              Color statusBg = const Color(0xFFDCFCE7);
              if (statusStr == 'PENDING' || statusStr == 'QUEUED') {
                statusColor = const Color(0xFF9A3412);
                statusBg = const Color(0xFFFFEDD5);
              } else if (statusStr == 'IN PROGRESS') {
                statusColor = const Color(0xFF1E3A8A);
                statusBg = const Color(0xFFDBEAFE);
              } else if (statusStr == 'CANCELLED') {
                statusColor = const Color(0xFF991B1B);
                statusBg = const Color(0xFFFEE2E2);
              }

              return Column(
                children: [
                  _buildTableRow(
                    vehicle: activity['vehicleName'] ?? 'Vehicle',
                    date: formattedDate,
                    service: activity['serviceName'] ?? 'Standard Wash',
                    status: statusStr,
                    amount: amountStr,
                    statusColor: statusColor,
                    statusBg: statusBg,
                  ),
                  const Divider(height: 1, color: Color(0xFFE2E8F0)),
                ],
              );
            }),
        ],
      ),
    );
  }

  Widget _buildTableHeader() {
    return Container(
      color: const Color(0xFFF8FAFC),
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
      child: const Row(
        children: [
          Expanded(flex: 3, child: _HeaderText("VEHICLE")),
          Expanded(flex: 2, child: _HeaderText("DATE")),
          Expanded(flex: 3, child: _HeaderText("SERVICE")),
          Expanded(flex: 2, child: _HeaderText("STATUS")),
          Expanded(
            flex: 1,
            child: Align(
              alignment: Alignment.centerRight,
              child: _HeaderText("AMOUNT"),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTableRow({
    required String vehicle,
    required String date,
    required String service,
    required String status,
    required String amount,
    required Color statusColor,
    required Color statusBg,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
      child: Row(
        children: [
          Expanded(
            flex: 3,
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(6),
                  decoration: BoxDecoration(
                    color: const Color(0xFFE0F2FE),
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: const Icon(
                    Icons.directions_car_outlined,
                    size: 16,
                    color: Color(0xFF0284C7),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    vehicle,
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: Color(0xFF0F172A),
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            flex: 2,
            child: Text(
              date,
              style: const TextStyle(fontSize: 13, color: Color(0xFF475569)),
            ),
          ),
          Expanded(
            flex: 3,
            child: Text(
              service,
              style: const TextStyle(fontSize: 13, color: Color(0xFF475569)),
              overflow: TextOverflow.ellipsis,
            ),
          ),
          Expanded(
            flex: 2,
            child: Align(
              alignment: Alignment.centerLeft,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: statusBg,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  status,
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.bold,
                    color: statusColor,
                    letterSpacing: 0.5,
                  ),
                ),
              ),
            ),
          ),
          Expanded(
            flex: 1,
            child: Align(
              alignment: Alignment.centerRight,
              child: Text(
                amount,
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: Color(0xFF0F172A),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildActivityTile(Map<String, dynamic> activity) {
    DateTime? d;
    final bDateRaw = activity['bookingDate'];
    if (bDateRaw != null) {
      if (bDateRaw is Timestamp) {
        d = bDateRaw.toDate();
      } else {
        d = DateTime.tryParse(bDateRaw.toString());
      }
    }
    
    String formattedDate = "Unknown Date";
    if (d != null) {
      const months = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"];
      formattedDate = "${months[d.month - 1]} ${d.day.toString().padLeft(2, '0')}";
    }

    final service = activity['serviceName'] ?? 'Standard Wash';
    final statusStr = (activity['status'] ?? 'COMPLETED').toString().toUpperCase();
    
    Color statusColor = const Color(0xFF10B981);
    Color statusBg = const Color(0xFFD1FAE5);
    if (statusStr == 'PENDING' || statusStr == 'QUEUED') {
      statusColor = const Color(0xFFF59E0B);
      statusBg = const Color(0xFFFEF3C7);
    } else if (statusStr == 'PROCESSED') {
      statusColor = const Color(0xFF3B82F6);
      statusBg = const Color(0xFFDBEAFE);
    } else if (statusStr == 'CANCELLED') {
      statusColor = const Color(0xFFEF4444);
      statusBg = const Color(0xFFFEE2E2);
    }

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFE2E8F0)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.02),
            blurRadius: 4,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: const Color(0xFFF1F5F9),
              borderRadius: BorderRadius.circular(8),
            ),
            child: const Icon(Icons.local_car_wash_outlined, color: Color(0xFF475569), size: 24),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  service,
                  style: GoogleFonts.inter(
                    fontSize: 14,
                    fontWeight: FontWeight.bold,
                    color: const Color(0xFF0F172A),
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 4),
                Text(
                  "$formattedDate • Station",
                  style: GoogleFonts.inter(
                    fontSize: 12,
                    color: const Color(0xFF64748B),
                  ),
                ),
              ],
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color: statusBg,
              borderRadius: BorderRadius.circular(4),
            ),
            child: Text(
              statusStr,
              style: GoogleFonts.inter(
                fontSize: 10,
                fontWeight: FontWeight.bold,
                color: statusColor,
                letterSpacing: 0.5,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _HeaderText extends StatelessWidget {
  final String text;
  const _HeaderText(this.text);

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: const TextStyle(
        fontSize: 11,
        fontWeight: FontWeight.bold,
        color: Color(0xFF64748B),
        letterSpacing: 1.0,
      ),
    );
  }
}
