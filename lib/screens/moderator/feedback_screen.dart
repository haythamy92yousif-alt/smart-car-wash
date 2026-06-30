import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:intl/intl.dart';
import '../../widgets/moderator_layout.dart';
import '../../services/audit_log_service.dart';

class FeedbackScreen extends StatefulWidget {
  const FeedbackScreen({super.key});

  @override
  State<FeedbackScreen> createState() => _FeedbackScreenState();
}

class _FeedbackScreenState extends State<FeedbackScreen> {
  final FirebaseFirestore _db = FirebaseFirestore.instance;
  String _filterRating = 'All';

  @override
  Widget build(BuildContext context) {
    return ModeratorLayout(
      currentRoute: '/mod/feedback',
      child: StreamBuilder<QuerySnapshot>(
        stream: _db.collection('feedbacks').orderBy('createdAt', descending: true).snapshots(),
        builder: (context, snapshot) {
          if (snapshot.hasError) return Center(child: Text('Error: ${snapshot.error}'));
          if (!snapshot.hasData) return const Center(child: CircularProgressIndicator());

          final docs = snapshot.data!.docs;
          
          double avgRating = 0;
          if (docs.isNotEmpty) {
            double sum = 0;
            for (var doc in docs) {
              final data = doc.data() as Map<String, dynamic>;
              sum += (data['rating'] ?? 0).toDouble();
            }
            avgRating = sum / docs.length;
          }

          final filtered = docs.where((doc) {
            final f = doc.data() as Map<String, dynamic>;
            final rating = (f['rating'] ?? 0).toDouble().toInt();
            final status = f['status'] ?? 'Pending';

            if (_filterRating == 'All') return true;
            if (_filterRating == '5★') return rating == 5;
            if (_filterRating == '4★') return rating == 4;
            if (_filterRating == '≤3★') return rating <= 3;
            if (_filterRating == 'Pending') return status == 'Pending';
            if (_filterRating == 'Escalated') return status == 'Escalated';
            return true;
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
                const Icon(Icons.rate_review_outlined,
                    size: 18, color: Color(0xFFF59E0B)),
                const SizedBox(width: 10),
                const Text(
                  'Customer Feedback',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: Color(0xFF0F172A),
                  ),
                ),
                const Spacer(),
                Container(
                  padding: const EdgeInsets.symmetric(
                      horizontal: 12, vertical: 4),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFEF3C7),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.star,
                          size: 13, color: Color(0xFFFBBF24)),
                      const SizedBox(width: 4),
                      Text(
                        '${avgRating.toStringAsFixed(1)} avg rating',
                        style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                          color: Color(0xFFD97706),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 16),
              ],
            ),
          ),
          const Divider(height: 1, color: Color(0xFFE2E8F0)),
          // Summary + filters row
          Container(
            color: const Color(0xFFF8FAFC),
            padding:
                const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
            child: Row(
              children: [
                _buildChip('All', _filterRating == 'All',
                    () => setState(() => _filterRating = 'All')),
                _buildChip('5★', _filterRating == '5★',
                    () => setState(() => _filterRating = '5★')),
                _buildChip('4★', _filterRating == '4★',
                    () => setState(() => _filterRating = '4★')),
                _buildChip('≤3★', _filterRating == '≤3★',
                    () => setState(() => _filterRating = '≤3★')),
                _buildChip('Pending', _filterRating == 'Pending',
                    () => setState(() => _filterRating = 'Pending')),
                _buildChip('Escalated', _filterRating == 'Escalated',
                    () => setState(() => _filterRating = 'Escalated'),
                    color: const Color(0xFFEF4444)),
              ],
            ),
          ),
          const Divider(height: 1, color: Color(0xFFE2E8F0)),
          // Feedback list
          Expanded(
            child: docs.isEmpty
              ? const Center(child: Text("No feedback available."))
              : SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: Column(
                children: filtered
                    .map((doc) => _buildFeedbackCard(doc))
                    .toList(),
              ),
            ),
          ),
        ],
      );
      },
    ),
    );
  }

  Widget _buildFeedbackCard(DocumentSnapshot doc) {
    final f = doc.data() as Map<String, dynamic>;
    final rating = (f['rating'] ?? 0).toDouble().toInt();
    final status = f['status'] ?? 'Pending';
    final docId = doc.id;
    final comment = f['comment'] ?? 'No comment provided.';

    String date = 'N/A';
    if (f['createdAt'] != null) {
      DateTime dt = (f['createdAt'] as Timestamp).toDate();
      date = DateFormat('yyyy-MM-dd').format(dt);
    }

    Color statusColor;
    Color statusBg;
    switch (status) {
      case 'Pending':
        statusColor = const Color(0xFFD97706);
        statusBg = const Color(0xFFFEF3C7);
        break;
      case 'Reviewed':
        statusColor = const Color(0xFF10B981);
        statusBg = const Color(0xFFDCFCE7);
        break;
      case 'Escalated':
        statusColor = const Color(0xFFEF4444);
        statusBg = const Color(0xFFFEE2E2);
        break;
      default:
        statusColor = const Color(0xFF64748B);
        statusBg = const Color(0xFFF1F5F9);
    }

    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: rating <= 2
              ? const Color(0xFFFECACA)
              : const Color(0xFFE2E8F0),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.02),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          FutureBuilder<DocumentSnapshot>(
            future: f['userId'] != null ? _db.collection('users').doc(f['userId']).get() : null,
            builder: (context, userSnap) {
              String customerName = 'Customer';
              String avatarLetters = 'C';
              if (userSnap.hasData && userSnap.data!.exists) {
                final uData = userSnap.data!.data() as Map<String, dynamic>?;
                if (uData != null) {
                  customerName = uData['name'] ?? uData['fullName'] ?? customerName;
                  if (customerName.isNotEmpty) {
                    final parts = customerName.split(' ');
                    if (parts.length > 1) {
                      avatarLetters = '${parts[0][0]}${parts[1][0]}'.toUpperCase();
                    } else {
                      avatarLetters = customerName[0].toUpperCase();
                    }
                  }
                }
              }
              return FutureBuilder<DocumentSnapshot>(
                future: f['centerId'] != null ? _db.collection('car_wash_centers').doc(f['centerId']).get() : null,
                builder: (context, centerSnap) {
                  String centerName = 'Wash Center';
                  if (centerSnap.hasData && centerSnap.data!.exists) {
                    final cData = centerSnap.data!.data() as Map<String, dynamic>?;
                    if (cData != null && cData.containsKey('centerName')) {
                      centerName = cData['centerName'] ?? centerName;
                    }
                  }
                  String serviceName = f['serviceName'] ?? 'Standard Wash';

                  return Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      CircleAvatar(
                        radius: 20,
                        backgroundColor: const Color(0xFF6366F1),
                        child: Text(
                          avatarLetters,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 13,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text(
                                  customerName,
                                  style: const TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.bold,
                                    color: Color(0xFF0F172A),
                                  ),
                                ),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 8, vertical: 3),
                                  decoration: BoxDecoration(
                                    color: statusBg,
                                    borderRadius: BorderRadius.circular(20),
                                  ),
                                  child: Text(
                                    status,
                                    style: TextStyle(
                                      fontSize: 9,
                                      fontWeight: FontWeight.bold,
                                      color: statusColor,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 4),
                            Row(
                              children: [
                                const Icon(Icons.store_outlined,
                                    size: 11, color: Color(0xFF94A3B8)),
                                const SizedBox(width: 4),
                                Text(centerName,
                                    style: const TextStyle(
                                        fontSize: 11,
                                        color: Color(0xFF64748B))),
                                const SizedBox(width: 10),
                                const Icon(Icons.local_car_wash_outlined,
                                    size: 11, color: Color(0xFF94A3B8)),
                                const SizedBox(width: 4),
                                Text(serviceName,
                                    style: const TextStyle(
                                        fontSize: 11,
                                        color: Color(0xFF64748B))),
                                const SizedBox(width: 10),
                                const Icon(Icons.calendar_today_outlined,
                                    size: 11, color: Color(0xFF94A3B8)),
                                const SizedBox(width: 4),
                                Text(date,
                                    style: const TextStyle(
                                        fontSize: 11,
                                        color: Color(0xFF64748B))),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ],
                  );
                }
              );
            }
          ),
          const SizedBox(height: 12),
          // Stars
          Row(
            children: List.generate(5, (i) {
              return Icon(
                i < rating ? Icons.star : Icons.star_border,
                size: 16,
                color: const Color(0xFFFBBF24),
              );
            }),
          ),
          const SizedBox(height: 10),
          Text(
            comment,
            style: const TextStyle(
              fontSize: 13,
              color: Color(0xFF334155),
              height: 1.5,
            ),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              if (status == 'Pending' || status == 'Escalated')
                ElevatedButton(
                  onPressed: () {
                    _db.collection('feedbacks').doc(docId).update({'status': 'Reviewed'});
                    AuditLogService.log(
                      action: 'feedback.mark_reviewed',
                      targetType: 'feedback',
                      targetId: docId,
                      centerId: f['centerId']?.toString(),
                      details: {'fromStatus': status, 'rating': rating},
                    );
                  },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF6366F1),
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(
                        horizontal: 14, vertical: 8),
                    textStyle: const TextStyle(
                        fontSize: 11, fontWeight: FontWeight.w600),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(6)),
                    elevation: 0,
                  ),
                  child: const Text('Mark Reviewed'),
                ),
              const SizedBox(width: 10),
              if (status != 'Escalated')
                OutlinedButton(
                  onPressed: () {
                    _db.collection('feedbacks').doc(docId).update({'status': 'Escalated'});
                    AuditLogService.log(
                      action: 'feedback.escalate',
                      targetType: 'feedback',
                      targetId: docId,
                      centerId: f['centerId']?.toString(),
                      details: {'fromStatus': status, 'rating': rating},
                    );
                  },
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 14, vertical: 8),
                    textStyle: const TextStyle(
                        fontSize: 11, fontWeight: FontWeight.w600),
                    side: const BorderSide(color: Color(0xFFEF4444)),
                    foregroundColor: const Color(0xFFEF4444),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(6)),
                  ),
                  child: const Text('Escalate'),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildChip(String label, bool active, VoidCallback onTap,
      {Color color = const Color(0xFF6366F1)}) {
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          padding:
              const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
          decoration: BoxDecoration(
            color: active ? color : Colors.white,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
                color: active ? color : const Color(0xFFE2E8F0)),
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
