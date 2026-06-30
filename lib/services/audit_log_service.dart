import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

/// Writes an immutable audit trail entry for a privileged action.
///
/// Audit logs cannot be edited or deleted by anyone through the app
/// (see firestore.rules `match /audit_logs/{logId}`) — they are a
/// permanent record so disputes ("who deleted this user?", "who
/// changed this price?", "who cancelled my booking?") can always be
/// answered.
///
/// Usage:
///   await AuditLogService.log(
///     action: 'user.delete',
///     targetType: 'user',
///     targetId: userId,
///     centerId: centerId,
///     details: {'deletedEmail': email},
///   );
class AuditLogService {
  static final FirebaseFirestore _db = FirebaseFirestore.instance;
  static final FirebaseAuth _auth = FirebaseAuth.instance;

  /// Records one audit log entry. Never throws — a failed audit write
  /// must not block the actual operation the caller is performing.
  static Future<void> log({
    required String action,
    required String targetType,
    required String targetId,
    String? centerId,
    Map<String, dynamic>? details,
  }) async {
    try {
      final user = _auth.currentUser;
      if (user == null) return;

      String actorRole = 'unknown';
      String actorName = user.email ?? 'unknown';
      try {
        final userDoc = await _db.collection('users').doc(user.uid).get();
        actorRole = userDoc.data()?['role'] ?? 'unknown';
        actorName = userDoc.data()?['fullName'] ?? actorName;
      } catch (_) {
        // Fall back to the defaults above if the user doc can't be read.
      }

      await _db.collection('audit_logs').add({
        'actorId': user.uid,
        'actorName': actorName,
        'actorRole': actorRole,
        'action': action,
        'targetType': targetType,
        'targetId': targetId,
        if (centerId != null) 'centerId': centerId,
        if (details != null) 'details': details,
        'createdAt': FieldValue.serverTimestamp(),
      });
    } catch (e) {
      // Audit logging is best-effort. A logging failure must never
      // prevent the underlying admin/staff action from completing.
      // ignore: avoid_print
      print('AuditLogService: failed to write log for "$action": $e');
    }
  }
}
