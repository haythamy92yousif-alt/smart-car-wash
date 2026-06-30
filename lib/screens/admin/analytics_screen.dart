import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../../widgets/admin_layout.dart';

class AnalyticsScreen extends StatefulWidget {
  const AnalyticsScreen({super.key});

  @override
  State<AnalyticsScreen> createState() => _AnalyticsScreenState();
}

class _AnalyticsScreenState extends State<AnalyticsScreen> {
  final FirebaseFirestore _db = FirebaseFirestore.instance;
  final FirebaseAuth _auth = FirebaseAuth.instance;
  String? _adminCenterId;
  String? _userAvatarUrl;
  String _currency = "\$";

  double _totalRevenue = 0.0;
  double _onlineRevenue = 0.0;
  double _walkinRevenue = 0.0;
  int _activeBookingsCount = 0;
  int _loyaltySignups = 0;
  double _bayUtilization = 0.0;
  double _returningCustomersPct = 0.0;
  List<Map<String, dynamic>> _peakHoursData = [];
  List<Map<String, dynamic>> _topServicesData = [];
  Map<String, String> _serviceNamesCache = {};
  bool _isLoading = true;
  String _selectedFilter = 'ALL TIME';
  final List<String> _filters = ['ALL TIME', 'TODAY', 'THIS WEEK', 'THIS MONTH'];

  @override
  void initState() {
    super.initState();
    _fetchAdminData();
  }

  Future<void> _fetchAdminData() async {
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
  }

  Future<void> _fetchKPIs() async {
    if (_adminCenterId == null) return;
    try {
      // 0. Fetch Services to cache names
      final servicesQuery = await _db.collection('services').where('centerId', isEqualTo: _adminCenterId).get();
      Map<String, String> servicesCache = {};
      for (var doc in servicesQuery.docs) {
        servicesCache[doc.id] = doc.data()['serviceName'] ?? 'Unknown Service';
      }

      // Date filters
      DateTime now = DateTime.now();
      DateTime? threshold;
      if (_selectedFilter == 'TODAY') {
        threshold = DateTime(now.year, now.month, now.day);
      } else if (_selectedFilter == 'THIS WEEK') {
        DateTime startOfWeek = now.subtract(Duration(days: now.weekday - 1));
        threshold = DateTime(startOfWeek.year, startOfWeek.month, startOfWeek.day);
      } else if (_selectedFilter == 'THIS MONTH') {
        threshold = DateTime(now.year, now.month, 1);
      }

      // 1. Total Revenue & Breakdown
      final txQuery = await _db.collection('transactions').where('centerId', isEqualTo: _adminCenterId).get();
      double revenue = 0.0;
      double onlineRev = 0.0;
      double walkinRev = 0.0;
      for (var doc in txQuery.docs) {
        DateTime? tDate;
        final tDateRaw = doc.data()['transactionDate'];
        if (tDateRaw != null) {
          if (tDateRaw is Timestamp) tDate = tDateRaw.toDate();
          else tDate = DateTime.tryParse(tDateRaw.toString());
        }
        if (threshold != null && (tDate == null || tDate.isBefore(threshold))) {
          continue;
        }

        final amount = (doc.data()['amount'] ?? 0.0).toDouble();
        revenue += amount;
        final method = doc.data()['paymentMethod'] ?? '';
        final cName = doc.data()['customerName'] ?? '';
        final cId = doc.data()['userId'] ?? '';
        
        bool isWalkin = false;
        if (method == 'cash') {
          isWalkin = true;
        } else if (cName == 'Walk-in Customer' || cName.toString().toLowerCase().contains('walk')) {
          isWalkin = true;
        } else if (cId.isEmpty && method == 'card') {
          isWalkin = true;
        }

        if (isWalkin) {
          walkinRev += amount;
        } else {
          onlineRev += amount;
        }
      }

      // 2. Active Bookings, Peak Hours, Top Services, Returning Customers
      final bookingsQuery = await _db.collection('bookings').where('centerId', isEqualTo: _adminCenterId).get();
      int activeCount = 0;
      Map<int, int> hourCounts = {};
      Map<String, int> serviceCounts = {};
      Map<String, int> userBookingCounts = {};
      int todayBookings = 0;
      final startOfDay = DateTime(DateTime.now().year, DateTime.now().month, DateTime.now().day);
      
      for (var doc in bookingsQuery.docs) {
        final data = doc.data();
        // Time & Date stats
        final dateRaw = data['bookingDate'];
        DateTime? dt;
        if (dateRaw != null) {
          if (dateRaw is Timestamp) {
            dt = dateRaw.toDate();
          } else {
            dt = DateTime.tryParse(dateRaw.toString());
          }
        }
        
        if (threshold != null && (dt == null || dt.isBefore(threshold))) {
          continue;
        }

        final status = data['status'] ?? '';
        if (['pending', 'confirmed', 'in_progress', 'queued'].contains(status)) {
          activeCount++;
        }

        if (dt != null) {
          hourCounts[dt.hour] = (hourCounts[dt.hour] ?? 0) + 1;
          if (dt.isAfter(startOfDay)) todayBookings++;
        }

        // Service stats
        final sId = data['serviceId'] ?? '';
        if (sId.isNotEmpty) {
          serviceCounts[sId] = (serviceCounts[sId] ?? 0) + 1;
        }

        // Customer returning stats
        String uId = data['userId'] ?? '';
        if (uId.isEmpty) uId = data['customerEmail'] ?? '';
        if (uId.isEmpty) uId = data['customerName'] ?? '';
        
        if (uId.isNotEmpty) {
          userBookingCounts[uId] = (userBookingCounts[uId] ?? 0) + 1;
        }
      }

      // Calculate Peak Hours
      List<Map<String, dynamic>> peakHours = [];
      int maxCount = 1;
      for (var v in hourCounts.values) { if (v > maxCount) maxCount = v; }
      for (int i = 9; i <= 15; i++) {
        final count = hourCounts[i] ?? 0;
        peakHours.add({
          "time": "${i.toString().padLeft(2, '0')}:00",
          "level": count / maxCount,
        });
      }

      // Calculate Top Services
      var sortedServices = serviceCounts.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
      int totalBookedServices = sortedServices.fold(0, (sum, e) => sum + e.value);
      List<Map<String, dynamic>> topServices = [];
      for (int i = 0; i < sortedServices.length && i < 3; i++) {
        topServices.add({
          "id": sortedServices[i].key,
          "name": servicesCache[sortedServices[i].key] ?? sortedServices[i].key,
          "pct": totalBookedServices > 0 ? sortedServices[i].value / totalBookedServices : 0.0,
        });
      }

      // Calculate Returning Customers
      int returningUsers = 0;
      for (var count in userBookingCounts.values) {
        if (count > 1) returningUsers++;
      }
      double returningPct = userBookingCounts.isEmpty ? 0.0 : (returningUsers / userBookingCounts.length);

      // Bay utilization (rough estimate based on max capacity of ~20 per day)
      double bayUtil = (todayBookings / 20.0);
      if (bayUtil > 1.0) bayUtil = 1.0;
      
      // 3. Total Customers
      int customersCount = 0;
      try {
        final customersQuery = await _db.collection('users').where('role', isEqualTo: 'customer').get();
        for (var doc in customersQuery.docs) {
          final cId = doc.data()['centerId'];
          // Count if centerId matches, or if it's null/empty (fallback for manually created users)
          if (cId == _adminCenterId || cId == null || cId == '') {
            customersCount++;
          }
        }
      } catch (e) {
        print("Users query permission error: $e");
      }

      if (mounted) {
        setState(() {
          _serviceNamesCache = servicesCache;
          _totalRevenue = revenue;
          _onlineRevenue = onlineRev;
          _walkinRevenue = walkinRev;
          _activeBookingsCount = activeCount;
          _peakHoursData = peakHours;
          _topServicesData = topServices;
          _loyaltySignups = customersCount;
          _bayUtilization = bayUtil;
          _returningCustomersPct = returningPct;
          _isLoading = false;
        });
      }
    } catch (e) {
      print("Error fetching analytics: $e");
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return AdminLayout(
      currentRoute: '/admin/analytics',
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
                  _buildKpiCards(),
                  const SizedBox(height: 28),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(flex: 3, child: _buildRevenueChart()),
                      const SizedBox(width: 20),
                      Expanded(
                        flex: 2,
                        child: Column(
                          children: [
                            _buildLoyaltyTiers(),
                            const SizedBox(height: 16),
                            _buildChurnRate(),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 28),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(flex: 3, child: _buildRecentActivity()),
                      const SizedBox(width: 20),
                      Expanded(flex: 2, child: _buildPeakHours()),
                    ],
                  ),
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
                  Text("Search operations...", style: TextStyle(color: Color(0xFF94A3B8), fontSize: 13)),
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
                    backgroundImage: _userAvatarUrl != null && _userAvatarUrl!.isNotEmpty ? NetworkImage(_userAvatarUrl!) : null,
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
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        const Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text("Analytics Overview", style: TextStyle(fontSize: 26, fontWeight: FontWeight.bold, color: Color(0xFF0F172A))),
            SizedBox(height: 6),
            Text("Monitoring enterprise operational performance and revenue stream.", style: TextStyle(fontSize: 13, color: Color(0xFF64748B))),
          ],
        ),
        PopupMenuButton<String>(
          initialValue: _selectedFilter,
          onSelected: (val) {
            setState(() {
              _selectedFilter = val;
              _isLoading = true;
            });
            _fetchKPIs();
          },
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            decoration: BoxDecoration(
              border: Border.all(color: const Color(0xFFE2E8F0)),
              borderRadius: BorderRadius.circular(6),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.calendar_today_outlined, size: 14, color: Color(0xFF0F172A)),
                const SizedBox(width: 8),
                Text("$_selectedFilter  ▾", style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Color(0xFF0F172A), letterSpacing: 0.5)),
              ],
            ),
          ),
          itemBuilder: (context) {
            return _filters.map((f) => PopupMenuItem(value: f, child: Text(f))).toList();
          },
        ),
      ],
    );
  }

  Widget _buildKpiCards() {
    return Row(
      children: [
        Expanded(child: _buildKpiCard("TOTAL REVENUE", "$_currency${_totalRevenue.toStringAsFixed(2)}", null, "All time collections", true, Icons.monetization_on_outlined)),
        const SizedBox(width: 16),
        Expanded(child: _buildKpiCard("ACTIVE BOOKINGS", "$_activeBookingsCount", null, "Currently active/pending", null, Icons.calendar_month_outlined)),
        const SizedBox(width: 16),
        Expanded(child: _buildKpiCard("BAY UTILIZATION", "${(_bayUtilization * 100).toStringAsFixed(1)}%", null, "Average daily usage", true, Icons.local_car_wash_outlined)),
        const SizedBox(width: 16),
        Expanded(child: _buildKpiCard("TOTAL CUSTOMERS", "$_loyaltySignups", null, "Registered accounts", null, Icons.people_alt_outlined)),
      ],
    );
  }

  Widget _buildKpiCard(String title, String value, String? change, String? sub, bool? isPositive, IconData icon) {
    Color changeColor = isPositive == null ? const Color(0xFF0284C7) : (isPositive ? const Color(0xFF16A34A) : const Color(0xFFDC2626));
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(title, style: const TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Color(0xFF64748B), letterSpacing: 0.8)),
              Icon(icon, size: 18, color: const Color(0xFF38BDF8)),
            ],
          ),
          const SizedBox(height: 12),
          Text(value, style: const TextStyle(fontSize: 28, fontWeight: FontWeight.bold, color: Color(0xFF0F172A))),
          if (change != null) ...[
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
              decoration: BoxDecoration(color: (isPositive ?? true) ? const Color(0xFFDCFCE7) : const Color(0xFFFEE2E2), borderRadius: BorderRadius.circular(4)),
              child: Text(change, style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: changeColor)),
            ),
          ],
          if (sub != null) ...[
            const SizedBox(height: 8),
            Text(sub, style: const TextStyle(fontSize: 11, color: Color(0xFF64748B))),
          ],
        ],
      ),
    );
  }

  Widget _buildRevenueChart() {
    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(8), border: Border.all(color: const Color(0xFFE2E8F0))),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text("Revenue Breakdown: Online vs. Walk-in", style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: Color(0xFF0F172A))),
              Row(
                children: [
                  Container(width: 10, height: 10, decoration: const BoxDecoration(color: Color(0xFF0E7490), shape: BoxShape.circle)),
                  const SizedBox(width: 4),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text("Online/App", style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Color(0xFF38BDF8))),
                      Text("$_currency${_onlineRevenue.toStringAsFixed(2)}", style: const TextStyle(fontSize: 12, color: Color(0xFF64748B))),
                    ],
                  ),
                  const SizedBox(width: 12),
                  Container(width: 10, height: 10, decoration: const BoxDecoration(color: Color(0xFF7DD3FC), shape: BoxShape.circle)),
                  const SizedBox(width: 4),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text("Walk-in", style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Color(0xFF0EA5E9))),
                      Text("$_currency${_walkinRevenue.toStringAsFixed(2)}", style: const TextStyle(fontSize: 12, color: Color(0xFF64748B))),
                    ],
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 24),
          SizedBox(
            height: 160,
            child: _totalRevenue == 0 
              ? const Center(child: Text("No revenue data available.", style: TextStyle(color: Color(0xFF94A3B8))))
              : Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: [
                    _buildBar(_onlineRevenue / _totalRevenue * 0.5, _walkinRevenue / _totalRevenue * 0.5),
                    _buildBar(_onlineRevenue / _totalRevenue * 0.6, _walkinRevenue / _totalRevenue * 0.6),
                    _buildBar(_onlineRevenue / _totalRevenue * 0.8, _walkinRevenue / _totalRevenue * 0.8),
                    _buildBar(_onlineRevenue / _totalRevenue * 0.7, _walkinRevenue / _totalRevenue * 0.7),
                    _buildBar(_onlineRevenue / _totalRevenue * 0.9, _walkinRevenue / _totalRevenue * 0.9),
                  ],
                ),
          ),
        ],
      ),
    );
  }

  Widget _buildBar(double onlineFactor, double walkinFactor) {
    return Column(
      mainAxisAlignment: MainAxisAlignment.end,
      children: [
        Container(
          width: 20,
          height: 160 * walkinFactor,
          decoration: const BoxDecoration(color: Color(0xFF7DD3FC), borderRadius: BorderRadius.vertical(top: Radius.circular(3))),
        ),
        Container(
          width: 20,
          height: 160 * onlineFactor,
          decoration: const BoxDecoration(color: Color(0xFF0E7490), borderRadius: BorderRadius.zero),
        ),
      ],
    );
  }

  Widget _buildLoyaltyTiers() {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(color: const Color(0xFF1E293B), borderRadius: BorderRadius.circular(8)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text("Top Services", style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: Colors.white)),
          const SizedBox(height: 20),
          if (_topServicesData.isEmpty)
            const Text("No services booked yet.", style: TextStyle(color: Color(0xFF94A3B8), fontSize: 12))
          else
            ..._topServicesData.map((s) => Padding(
              padding: const EdgeInsets.only(bottom: 16),
              child: _buildTierRow(
                (s['name'] as String).toUpperCase(), 
                "${((s['pct'] as double) * 100).toStringAsFixed(0)}%", 
                s['pct'] as double
              ),
            )),
        ],
      ),
    );
  }

  Widget _buildTierRow(String label, String pct, double val) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(label, style: const TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Color(0xFF94A3B8), letterSpacing: 0.8)),
            Text(pct, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Colors.white)),
          ],
        ),
        const SizedBox(height: 8),
        ClipRRect(
          borderRadius: BorderRadius.circular(3),
          child: LinearProgressIndicator(value: val, backgroundColor: const Color(0xFF334155), valueColor: const AlwaysStoppedAnimation<Color>(Color(0xFF38BDF8)), minHeight: 5),
        ),
      ],
    );
  }

  Widget _buildChurnRate() {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(8), border: Border.all(color: const Color(0xFFE2E8F0))),
      child: Row(
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text("RETURNING CUSTOMERS", style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Color(0xFF38BDF8), letterSpacing: 0.8)),
              const SizedBox(height: 8),
              Text("${(_returningCustomersPct * 100).toStringAsFixed(0)}%", style: const TextStyle(fontSize: 28, fontWeight: FontWeight.bold, color: Color(0xFF0F172A))),
            ],
          ),
          const Spacer(),
          SizedBox(
            width: 60,
            height: 60,
            child: CircularProgressIndicator(value: _returningCustomersPct, backgroundColor: const Color(0xFFE2E8F0), valueColor: const AlwaysStoppedAnimation<Color>(Color(0xFF38BDF8)), strokeWidth: 6),
          ),
        ],
      ),
    );
  }

  Widget _buildRecentActivity() {
    return Container(
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(8), border: Border.all(color: const Color(0xFFE2E8F0))),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.all(20),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text("Recent Activity", style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: Color(0xFF0F172A))),
                TextButton(onPressed: () {}, child: const Text("View Live", style: TextStyle(fontSize: 12, color: Color(0xFF0284C7), fontWeight: FontWeight.w600))),
              ],
            ),
          ),
          const Divider(height: 1, color: Color(0xFFE2E8F0)),
          Container(
            color: const Color(0xFFF8FAFC),
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
            child: const Row(
              children: [
                Expanded(flex: 2, child: Text("DATE", style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Color(0xFF64748B), letterSpacing: 0.8))),
                Expanded(flex: 2, child: Text("VEHICLE", style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Color(0xFF64748B), letterSpacing: 0.8))),
                Expanded(flex: 2, child: Text("SERVICE NAME", style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Color(0xFF64748B), letterSpacing: 0.8))),
                Expanded(flex: 2, child: Text("STATUS", style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Color(0xFF64748B), letterSpacing: 0.8))),
                Expanded(flex: 1, child: Text("RATING", style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Color(0xFF64748B), letterSpacing: 0.8))),
                Expanded(flex: 1, child: Align(alignment: Alignment.centerRight, child: Text("TOTAL", style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Color(0xFF64748B), letterSpacing: 0.8)))),
              ],
            ),
          ),
          StreamBuilder<QuerySnapshot>(
            stream: _db.collection('bookings').where('centerId', isEqualTo: _adminCenterId).limit(5).snapshots(),
            builder: (context, snapshot) {
              if (snapshot.connectionState == ConnectionState.waiting) return const Padding(padding: EdgeInsets.all(20), child: Center(child: CircularProgressIndicator()));
              if (snapshot.hasError) return const Padding(padding: EdgeInsets.all(20), child: Text("Error loading recent activity"));
              
              var docs = snapshot.data?.docs ?? [];
              if (docs.isEmpty) return const Padding(padding: EdgeInsets.all(20), child: Text("No bookings yet."));
              
              // Sort memory manually
              docs.sort((a, b) {
                String getSortDate(dynamic dateRaw) {
                  if (dateRaw == null) return '';
                  if (dateRaw is Timestamp) return dateRaw.toDate().toIso8601String();
                  return dateRaw.toString();
                }
                return getSortDate(b['bookingDate']).compareTo(getSortDate(a['bookingDate']));
              });

              return ListView.separated(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: docs.length,
                separatorBuilder: (context, index) => const Divider(height: 1, color: Color(0xFFF1F5F9)),
                itemBuilder: (context, index) {
                  final data = docs[index].data() as Map<String, dynamic>;
                  final sId = data['serviceId'] ?? '';
                  final sName = _serviceNamesCache[sId] ?? 'Unknown Service';
                  
                  String displayTime = 'N/A';
                  final dateRaw = data['bookingDate'];
                  if (dateRaw != null) {
                    if (dateRaw is Timestamp) {
                      final dt = dateRaw.toDate();
                      displayTime = "${dt.year}-${dt.month.toString().padLeft(2,'0')}-${dt.day.toString().padLeft(2,'0')} ${dt.hour.toString().padLeft(2,'0')}:${dt.minute.toString().padLeft(2,'0')}";
                    } else {
                      final parsed = DateTime.tryParse(dateRaw.toString());
                      if (parsed != null) {
                        displayTime = "${parsed.year}-${parsed.month.toString().padLeft(2,'0')}-${parsed.day.toString().padLeft(2,'0')} ${parsed.hour.toString().padLeft(2,'0')}:${parsed.minute.toString().padLeft(2,'0')}";
                      } else {
                        displayTime = dateRaw.toString();
                      }
                    }
                  }

                  return FutureBuilder<QuerySnapshot>(
                    future: FirebaseFirestore.instance.collection('feedbacks').where('bookingId', isEqualTo: docs[index].id).limit(1).get(),
                    builder: (context, fSnap) {
                      dynamic rating = data['rating'];
                      if (rating == null && fSnap.hasData && fSnap.data!.docs.isNotEmpty) {
                        rating = fSnap.data!.docs.first['rating'];
                      }
                      return _buildActivityRow(
                        displayTime,
                        data['vehicleName'] ?? 'Vehicle',
                        sName,
                        data['status'] ?? 'pending',
                        rating,
                        "$_currency${(data['totalAmount'] ?? 0.0).toString()}",
                      );
                    }
                  );
                },
              );
            }
          ),
        ],
      ),
    );
  }

  Widget _buildActivityRow(String date, String vehicle, String service, String status, dynamic rating, String amount) {
    Color statusBg, statusFg, dotColor;
    String displayStatus = status.toLowerCase();
    
    if (displayStatus == 'completed') {
      statusBg = const Color(0xFFDCFCE7);
      statusFg = const Color(0xFF166534);
      dotColor = const Color(0xFF16A34A);
    } else if (displayStatus == 'in_progress') {
      statusBg = const Color(0xFFE0F2FE);
      statusFg = const Color(0xFF0369A1);
      dotColor = const Color(0xFF0284C7);
    } else {
      statusBg = const Color(0xFFFEF9C3);
      statusFg = const Color(0xFF854D0E);
      dotColor = const Color(0xFFCA8A04);
    }

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
      child: Row(
        children: [
          Expanded(flex: 2, child: Text(date, style: const TextStyle(fontSize: 13, color: Color(0xFF0F172A), fontWeight: FontWeight.w500))),
          Expanded(flex: 2, child: Text(vehicle, style: const TextStyle(fontSize: 13, color: Color(0xFF475569)))),
          Expanded(
            flex: 2,
            child: Align(
              alignment: Alignment.centerLeft,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(color: const Color(0xFFE0F2FE), borderRadius: BorderRadius.circular(4)),
                child: Text(service.length > 10 ? "${service.substring(0, 10)}..." : service, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: Color(0xFF0369A1))),
              ),
            ),
          ),
          Expanded(
            flex: 2,
            child: Row(
              children: [
                Container(width: 7, height: 7, decoration: BoxDecoration(color: dotColor, shape: BoxShape.circle)),
                const SizedBox(width: 6),
                Text(status.toUpperCase(), style: TextStyle(fontSize: 12, color: statusFg)),
              ],
            ),
          ),
          Expanded(
            flex: 1,
            child: rating != null
                ? Row(
                    children: [
                      const Icon(Icons.star, color: Color(0xFFF59E0B), size: 14),
                      const SizedBox(width: 4),
                      Text("$rating", style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Color(0xFF0F172A))),
                    ],
                  )
                : const Text("N/A", style: TextStyle(fontSize: 12, color: Color(0xFF94A3B8))),
          ),
          Expanded(
            flex: 1,
            child: Align(
              alignment: Alignment.centerRight,
              child: Text(amount, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: Color(0xFF0F172A))),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPeakHours() {
    final hours = _peakHoursData.isEmpty 
      ? [
          {"time": "09:00", "level": 0.0},
          {"time": "10:00", "level": 0.0},
          {"time": "11:00", "level": 0.0},
          {"time": "12:00", "level": 0.0},
          {"time": "13:00", "level": 0.0},
          {"time": "14:00", "level": 0.0},
          {"time": "15:00", "level": 0.0},
        ]
      : _peakHoursData;
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(8), border: Border.all(color: const Color(0xFFE2E8F0))),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text("Peak Hours", style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: Color(0xFF0F172A))),
          const SizedBox(height: 20),
          ...hours.map((h) => Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Row(
              children: [
                SizedBox(width: 44, child: Text(h["time"] as String, style: const TextStyle(fontSize: 11, color: Color(0xFF64748B)))),
                const SizedBox(width: 8),
                Expanded(
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(3),
                    child: LinearProgressIndicator(
                      value: h["level"] as double,
                      backgroundColor: const Color(0xFFE2E8F0),
                      valueColor: const AlwaysStoppedAnimation<Color>(Color(0xFF0E7490)),
                      minHeight: 6,
                    ),
                  ),
                ),
              ],
            ),
          )),
        ],
      ),
    );
  }
}
