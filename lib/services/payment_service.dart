import 'package:cloud_firestore/cloud_firestore.dart';
import '../models/transaction_model.dart';

class PaymentService {
  final FirebaseFirestore _db = FirebaseFirestore.instance;

  Future<bool> processPayment(TransactionModel transaction) async {
    try {
      // 1. Save transaction to database
      DocumentReference docRef = await _db.collection('transactions').add(transaction.toJson());
      
      // 2. Update booking payment status
      await _db.collection('bookings').doc(transaction.bookingId).update({
        'paymentStatus': transaction.paymentStatus,
      });
      
      return true;
    } catch (e) {
      print('Payment processing error: $e');
      return false;
    }
  }
  
  // Fetch transactions for center (Admin view)
  Stream<List<TransactionModel>> getCenterTransactions(List<String> bookingIds) {
    if (bookingIds.isEmpty) return Stream.value([]);
    
    return _db
        .collection('transactions')
        .where('bookingId', whereIn: bookingIds)
        .snapshots()
        .map((snapshot) => snapshot.docs
            .map((doc) => TransactionModel.fromJson(doc.data(), doc.id))
            .toList());
  }
}
