import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:intl/intl.dart';
import '../../widgets/moderator_layout.dart';

class BookingsMonitorScreen extends StatefulWidget {
  const BookingsMonitorScreen({super.key});

  @override
  State<BookingsMonitorScreen> createState() => _BookingsMonitorScreenState();
}

class _BookingsMonitorScreenState extends State<BookingsMonitorScreen> {
  final FirebaseFirestore _db = FirebaseFirestore.instance;
  String _filterStatus = 'All';

  String _mapStatus(String fsStatus) {
    switch (fsStatus.toLowerCase()) {
      case 'in_progress':
      case 'queued':
        return 'In Progress';
      case 'confirmed':
        return 'Confirmed';
      case 'completed':
        return 'Completed';
      case 'cancelled':
        return 'Cancelled';
      case 'pending':
      default:
        return 'Pending';
    }
  }

  Color _statusColor(String status) {
    switch (status) {
      case 'In Progress':
        return const Color(0xFF0EA5E9);
      case 'Pending':
        return const Color(0xFFD97706);
      case 'Confirmed':
        return const Color(0xFF6366F1);
      case 'Completed':
        return const Color(0xFF10B981);
      case 'Cancelled':
        return const Color(0xFFEF4444);
      default:
        return const Color(0xFF94A3B8);
    }
  }

  Color _statusBg(String status) {
    switch (status) {
      case 'In Progress':
        return const Color(0xFFE0F2FE);
      case 'Pending':
        return const Color(0xFFFEF3C7);
      case 'Confirmed':
        return const Color(0xFFEDE9FE);
      case 'Completed':
        return const Color(0xFFDCFCE7);
      case 'Cancelled':
        return const Color(0xFFFEE2E2);
      default:
        return const Color(0xFFF1F5F9);
    }
  }

  @override
  Widget build(BuildContext context) {
    return ModeratorLayout(
      currentRoute: '/mod/bookings',
      child: StreamBuilder<QuerySnapshot>(
        stream: _db.collection('bookings').orderBy('createdAt', descending: true).snapshots(),
        builder: (context, snapshot) {
          if (snapshot.hasError) return Center(child: Text('Error: ${snapshot.error}'));
          if (!snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }

          final docs = snapshot.data!.docs;
          final filtered = docs.where((doc) {
            final b = doc.data() as Map<String, dynamic>;
            final statusMatch = _filterStatus == 'All' || _mapStatus(b['status'] ?? 'pending') == _filterStatus;
            return statusMatch;
          }).toList();

          return Column(
            children: [
          // Top bar
          Container(
            height: 56,
            color: Colors.white,
            padding: const EdgeInsets.symmetric(horizontal: 24),
            child: Row(
              children: [
                const Icon(Icons.calendar_month_outlined,
                    size: 18, color: Color(0xFF6366F1)),
                const SizedBox(width: 10),
                const Text(
                  'Monitor Bookings',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: Color(0xFF0F172A),
                  ),
                ),
                const Spacer(),
                Container(
                  padding: const EdgeInsets.symmetric(
                      horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: const Color(0xFFEDE9FE),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    '${filtered.length} bookings',
                    style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                      color: Color(0xFF6366F1),
                    ),
                  ),
                ),
                const SizedBox(width: 16),
              ],
            ),
          ),
          const Divider(height: 1, color: Color(0xFFE2E8F0)),
          // Filters
          Container(
            color: const Color(0xFFF8FAFC),
            padding:
                const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
            child: Row(
              children: [
                const Text(
                  'Filter by:',
                  style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: Color(0xFF64748B)),
                ),
                const SizedBox(width: 16),
                _buildChip('All', _filterStatus == 'All',
                    () => setState(() => _filterStatus = 'All')),
                _buildChip('In Progress', _filterStatus == 'In Progress',
                    () => setState(() => _filterStatus = 'In Progress')),
                _buildChip('Pending', _filterStatus == 'Pending',
                    () => setState(() => _filterStatus = 'Pending')),
                _buildChip('Confirmed', _filterStatus == 'Confirmed',
                    () => setState(() => _filterStatus = 'Confirmed')),
                _buildChip('Completed', _filterStatus == 'Completed',
                    () => setState(() => _filterStatus = 'Completed')),
                _buildChip('Cancelled', _filterStatus == 'Cancelled',
                    () => setState(() => _filterStatus = 'Cancelled')),
              ],
            ),
          ),
          const Divider(height: 1, color: Color(0xFFE2E8F0)),
          // Table header
          Container(
            color: const Color(0xFFF1F5F9),
            padding:
                const EdgeInsets.symmetric(horizontal: 24, vertical: 10),
            child: const Row(
              children: [
                Expanded(
                    flex: 2,
                    child: _TH('BOOKING ID')),
                Expanded(
                    flex: 3,
                    child: _TH('CUSTOMER / VEHICLE')),
                Expanded(
                    flex: 2,
                    child: _TH('CENTER')),
                Expanded(
                    flex: 2,
                    child: _TH('SERVICE')),
                Expanded(
                    flex: 2,
                    child: _TH('DATE & TIME')),
                Expanded(
                    flex: 2,
                    child: _TH('STATUS')),
                SizedBox(width: 40),
              ],
            ),
          ),
          const Divider(height: 1, color: Color(0xFFE2E8F0)),
          // Table rows
          Expanded(
            child: filtered.isEmpty
                ? const Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.inbox_outlined,
                            size: 48, color: Color(0xFFCBD5E1)),
                        SizedBox(height: 12),
                        Text('No bookings match the filter.',
                            style: TextStyle(
                                color: Color(0xFF94A3B8), fontSize: 14)),
                      ],
                    ),
                  )
                : ListView.separated(
                    itemCount: filtered.length,
                    separatorBuilder: (_, __) =>
                        const Divider(height: 1, color: Color(0xFFF1F5F9)),
                    itemBuilder: (context, index) {
                      final doc = filtered[index];
                      final b = doc.data() as Map<String, dynamic>;
                      String bookingId = b['id'] ?? doc.id.substring(0, 7).toUpperCase();
                      if (!bookingId.startsWith('#')) bookingId = '#$bookingId';
                      String service = b['serviceName'] ?? 'Standard Wash';
                      
                      String date = 'N/A';
                      String time = 'N/A';
                      if (b['createdAt'] != null) {
                        DateTime dt = (b['createdAt'] as Timestamp).toDate();
                        date = DateFormat('yyyy-MM-dd').format(dt);
                        time = DateFormat('hh:mm a').format(dt);
                      }
                      
                      String uiStatus = _mapStatus(b['status'] ?? 'pending');

                      return Container(
                        color: Colors.white,
                        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
                        child: Row(
                          children: [
                            Expanded(
                              flex: 2,
                              child: Text(bookingId,
                                  style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: Color(0xFF0F172A))),
                            ),
                            Expanded(
                              flex: 3,
                              child: FutureBuilder<DocumentSnapshot>(
                                future: b['userId'] != null ? _db.collection('users').doc(b['userId']).get() : null,
                                builder: (context, userSnap) {
                                  String custName = 'Customer';
                                  if (userSnap.hasData && userSnap.data!.exists) {
                                    final uData = userSnap.data!.data() as Map<String, dynamic>?;
                                    if (uData != null) {
                                      custName = uData['name'] ?? uData['fullName'] ?? custName;
                                    }
                                  }
                                  return Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(custName, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w500, color: Color(0xFF334155))),
                                      const Text('Standard Vehicle • N/A', style: TextStyle(fontSize: 11, color: Color(0xFF94A3B8))),
                                    ],
                                  );
                                }
                              ),
                            ),
                            Expanded(
                              flex: 2,
                              child: FutureBuilder<DocumentSnapshot>(
                                future: b['centerId'] != null ? _db.collection('car_wash_centers').doc(b['centerId']).get() : null,
                                builder: (context, centerSnap) {
                                  String cName = 'Wash Center';
                                  if (centerSnap.hasData && centerSnap.data!.exists) {
                                    final data = centerSnap.data!.data() as Map<String, dynamic>?;
                                    if (data != null && data.containsKey('centerName')) {
                                      cName = data['centerName'] ?? cName;
                                    }
                                  }
                                  return Text(cName, style: const TextStyle(fontSize: 12, color: Color(0xFF475569)));
                                }
                              ),
                            ),
                            Expanded(
                              flex: 2,
                              child: Text(service, style: const TextStyle(fontSize: 12, color: Color(0xFF475569))),
                            ),
                            Expanded(
                              flex: 2,
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(date, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w500, color: Color(0xFF334155))),
                                  Text(time, style: const TextStyle(fontSize: 11, color: Color(0xFF94A3B8))),
                                ],
                              ),
                            ),
                            Expanded(
                              flex: 2,
                              child: Align(
                                alignment: Alignment.centerLeft,
                                child: Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                  decoration: BoxDecoration(
                                    color: _statusBg(uiStatus),
                                    borderRadius: BorderRadius.circular(20),
                                  ),
                                  child: Text(
                                    uiStatus,
                                    style: TextStyle(
                                      fontSize: 10,
                                      fontWeight: FontWeight.bold,
                                      color: _statusColor(uiStatus),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                            SizedBox(
                              width: 40,
                              child: IconButton(
                                icon: const Icon(Icons.more_vert, size: 16, color: Color(0xFF94A3B8)),
                                onPressed: () {},
                              ),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
          ),
        ],
      );
    },
    ),
    );
  }

  Widget _buildChip(String label, bool active, VoidCallback onTap) {
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          padding:
              const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
          decoration: BoxDecoration(
            color: active ? const Color(0xFF6366F1) : Colors.white,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: active
                  ? const Color(0xFF6366F1)
                  : const Color(0xFFE2E8F0),
            ),
          ),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: active ? Colors.white : const Color(0xFF64748B),
            ),
          ),
        ),
      ),
    );
  }
}

class _TH extends StatelessWidget {
  final String text;
  const _TH(this.text);

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: const TextStyle(
        fontSize: 9,
        fontWeight: FontWeight.bold,
        color: Color(0xFF64748B),
        letterSpacing: 0.8,
      ),
    );
  }
}
