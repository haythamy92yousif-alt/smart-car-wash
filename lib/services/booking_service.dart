import 'package:cloud_firestore/cloud_firestore.dart';
import '../models/booking_model.dart';

class BookingService {
  final FirebaseFirestore _db = FirebaseFirestore.instance;

  // Create a standard booking for a registered user
  Future<String?> createBooking(BookingModel booking) async {
    try {
      DocumentReference docRef = await _db.collection('bookings').add(booking.toJson());
      return docRef.id;
    } catch (e) {
      print('Error creating booking: $e');
      return null;
    }
  }

  // Generate a booking without requiring a registered customerId
  Future<String?> createWalkInBooking({
    required String walkInName,
    required String walkInPlate,
    required String centerId,
    required String serviceId,
    required String bookingDate,
    required String bookingTime,
    required double totalAmount,
  }) async {
    try {
      BookingModel walkInBooking = BookingModel(
        bookingId: '', // Firebase will generate
        isWalkIn: true,
        walkInName: walkInName,
        walkInPlate: walkInPlate,
        centerId: centerId,
        serviceId: serviceId,
        bookingDate: bookingDate,
        bookingTime: bookingTime,
        bookingStatus: 'Confirmed', // Usually auto-confirmed for walk-ins
        paymentStatus: 'Pending',
        totalAmount: totalAmount,
        createdAt: DateTime.now(),
      );

      DocumentReference docRef = await _db.collection('bookings').add(walkInBooking.toJson());
      return docRef.id;
    } catch (e) {
      print('Error creating walk-in booking: $e');
      return null;
    }
  }

  // Fetch bookings for a specific user
  Stream<List<BookingModel>> getUserBookings(String userId) {
    return _db
        .collection('bookings')
        .where('customerId', isEqualTo: userId)
        .orderBy('createdAt', descending: true)
        .snapshots()
        .map((snapshot) => snapshot.docs
            .map((doc) => BookingModel.fromJson(doc.data(), doc.id))
            .toList());
  }
}
