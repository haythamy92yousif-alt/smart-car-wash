import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:intl/intl.dart';
import '../../widgets/moderator_layout.dart';

/// Read-only viewer for the permanent audit trail (see AuditLogService
/// and firestore.rules `match /audit_logs/{logId}`). Moderators have
/// full cross-center visibility here — this is the screen that answers
/// "who deleted this user?", "who changed this price?", "who cancelled
/// this booking?".
class AuditLogScreen extends StatefulWidget {
  const AuditLogScreen({super.key});

  @override
  State<AuditLogScreen> createState() => _AuditLogScreenState();
}

class _AuditLogScreenState extends State<AuditLogScreen> {
  final FirebaseFirestore _db = FirebaseFirestore.instance;
  String _filterCategory = 'All';
  String _searchQuery = '';

  static const Map<String, String> _categoryPrefixes = {
    'Staff':    'staff.',
    'Services': 'service.',
    'Bookings': 'booking.',
    'Centers':  'center.',
    'Feedback': 'feedback.',
  };

  String _formatAction(String action) {
    final cleaned = action.replaceAll('.', ' ').replaceAll('_', ' ');
    return cleaned
        .split(' ')
        .map((w) => w.isEmpty ? w : '${w[0].toUpperCase()}${w.substring(1)}')
        .join(' ');
  }

  Color _actionColor(String action) {
    if (action.contains('delete') || action.contains('suspend') || action.contains('disable')) {
      return const Color(0xFFDC2626);
    }
    if (action.contains('create')) return const Color(0xFF16A34A);
    if (action.contains('escalate')) return const Color(0xFFEF4444);
    return const Color(0xFF6366F1);
  }

  @override
  Widget build(BuildContext context) {
    return ModeratorLayout(
      currentRoute: '/mod/audit-log',
      child: StreamBuilder<QuerySnapshot>(
        stream: _db
            .collection('audit_logs')
            .orderBy('createdAt', descending: true)
            .limit(200)
            .snapshots(),
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return Center(child: Text('Error: ${snapshot.error}'));
          }
          if (!snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }

          final docs = snapshot.data!.docs.where((doc) {
            final data = doc.data() as Map<String, dynamic>;
            final action = (data['action'] ?? '').toString();

            if (_filterCategory != 'All') {
              final prefix = _categoryPrefixes[_filterCategory];
              if (prefix == null || !action.startsWith(prefix)) return false;
            }

            if (_searchQuery.isNotEmpty) {
              final q = _searchQuery.toLowerCase();
              final actorName = (data['actorName'] ?? '').toString().toLowerCase();
              final targetId = (data['targetId'] ?? '').toString().toLowerCase();
              if (!actorName.contains(q) && !targetId.contains(q) && !action.toLowerCase().contains(q)) {
                return false;
              }
            }
            return true;
          }).toList();

          return Column(
            children: [
              _buildTopBar(),
              const Divider(height: 1, color: Color(0xFFE2E8F0)),
              _buildFilterRow(),
              const Divider(height: 1, color: Color(0xFFE2E8F0)),
              Expanded(
                child: docs.isEmpty
                    ? const Center(
                        child: Text(
                          "No audit log entries found.",
                          style: TextStyle(color: Color(0xFF64748B), fontSize: 14),
                        ),
                      )
                    : ListView.separated(
                        padding: const EdgeInsets.all(24),
                        itemCount: docs.length,
                        separatorBuilder: (context, index) => const SizedBox(height: 10),
                        itemBuilder: (context, index) => _buildLogCard(docs[index]),
                      ),
              ),
            ],
          );
        },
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
          const Icon(Icons.history, size: 18, color: Color(0xFF6366F1)),
          const SizedBox(width: 10),
          const Text(
            'Audit Log',
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Color(0xFF0F172A)),
          ),
          const SizedBox(width: 16),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(
              color: const Color(0xFFEEF2FF),
              borderRadius: BorderRadius.circular(20),
            ),
            child: const Text(
              'IMMUTABLE — entries cannot be edited or deleted',
              style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Color(0xFF6366F1)),
            ),
          ),
          const Spacer(),
          SizedBox(
            width: 280,
            height: 36,
            child: TextField(
              onChanged: (val) => setState(() => _searchQuery = val),
              decoration: InputDecoration(
                hintText: "Search actor, action, or target ID...",
                hintStyle: const TextStyle(color: Color(0xFF94A3B8), fontSize: 13),
                prefixIcon: const Icon(Icons.search, size: 16, color: Color(0xFF94A3B8)),
                filled: true,
                fillColor: const Color(0xFFF1F5F9),
                contentPadding: const EdgeInsets.symmetric(vertical: 0),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(6),
                  borderSide: BorderSide.none,
                ),
              ),
              style: const TextStyle(fontSize: 13),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFilterRow() {
    final categories = ['All', ..._categoryPrefixes.keys];
    return Container(
      color: const Color(0xFFF8FAFC),
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
      child: Row(
        children: categories.map((c) => _buildChip(c)).toList(),
      ),
    );
  }

  Widget _buildChip(String label) {
    final active = _filterCategory == label;
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: GestureDetector(
        onTap: () => setState(() => _filterCategory = label),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
          decoration: BoxDecoration(
            color: active ? const Color(0xFF6366F1) : Colors.white,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: active ? const Color(0xFF6366F1) : const Color(0xFFE2E8F0)),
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

  Widget _buildLogCard(DocumentSnapshot doc) {
    final data = doc.data() as Map<String, dynamic>;
    final action = (data['action'] ?? 'unknown').toString();
    final actorName = (data['actorName'] ?? 'Unknown').toString();
    final actorRole = (data['actorRole'] ?? 'unknown').toString();
    final targetType = (data['targetType'] ?? '').toString();
    final targetId = (data['targetId'] ?? '').toString();
    final details = data['details'] as Map<String, dynamic>?;

    String timestamp = 'Just now';
    if (data['createdAt'] is Timestamp) {
      timestamp = DateFormat('yyyy-MM-dd HH:mm:ss').format((data['createdAt'] as Timestamp).toDate());
    }

    final color = _actionColor(action);

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 8,
            height: 8,
            margin: const EdgeInsets.only(top: 6),
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text(
                      _formatAction(action),
                      style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: color),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      'on $targetType ($targetId)',
                      style: const TextStyle(fontSize: 11, color: Color(0xFF94A3B8)),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Row(
                  children: [
                    Text(
                      'by $actorName',
                      style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: Color(0xFF334155)),
                    ),
                    const SizedBox(width: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF1F5F9),
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: Text(
                        actorRole,
                        style: const TextStyle(fontSize: 9, fontWeight: FontWeight.bold, color: Color(0xFF64748B)),
                      ),
                    ),
                    const Spacer(),
                    Text(
                      timestamp,
                      style: const TextStyle(fontSize: 11, color: Color(0xFF94A3B8)),
                    ),
                  ],
                ),
                if (details != null && details.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 12,
                    runSpacing: 4,
                    children: details.entries.map((e) {
                      return Text(
                        '${e.key}: ${e.value}',
                        style: const TextStyle(fontSize: 11, color: Color(0xFF64748B)),
                      );
                    }).toList(),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}
