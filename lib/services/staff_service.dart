import 'package:cloud_firestore/cloud_firestore.dart';
import '../models/booking_model.dart';

class StaffService {
  final FirebaseFirestore _db = FirebaseFirestore.instance;

  // Fetch only center-specific assigned bookings
  Stream<List<BookingModel>> getAssignedBookings(String centerId) {
    return _db
        .collection('bookings')
        .where('centerId', isEqualTo: centerId)
        // Usually staff only needs today's bookings or active ones
        // .where('bookingDate', isEqualTo: _getTodayString())
        .snapshots()
        .map((snapshot) => snapshot.docs
            .map((doc) => BookingModel.fromJson(doc.data(), doc.id))
            .toList());
  }

  // Update only the status of the booking
  Future<void> updateBookingStatus(String bookingId, String newStatus) async {
    try {
      await _db.collection('bookings').doc(bookingId).update({
        'bookingStatus': newStatus,
      });
      
      // Optionally log the status change in staff_logs
    } catch (e) {
      print('Error updating booking status: $e');
    }
  }
}
