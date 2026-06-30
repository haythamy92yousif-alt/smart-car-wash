class TransactionModel {
  final String transactionId;
  final String bookingId;
  final String? userId; // Nullable if guest walk-in
  final String? walkInName; // Name if guest walk-in
  final double amount;
  final String paymentMethod; // e.g., 'Cash', 'Credit Card', 'Online'
  final String paymentStatus; // e.g., 'Pending', 'Paid', 'Failed'
  final DateTime? transactionDate;

  TransactionModel({
    required this.transactionId,
    required this.bookingId,
    this.userId,
    this.walkInName,
    required this.amount,
    required this.paymentMethod,
    required this.paymentStatus,
    this.transactionDate,
  });

  factory TransactionModel.fromJson(Map<String, dynamic> json, String documentId) {
    return TransactionModel(
      transactionId: documentId,
      bookingId: json['bookingId'] ?? '',
      userId: json['userId'],
      walkInName: json['walkInName'],
      amount: (json['amount'] ?? 0.0).toDouble(),
      paymentMethod: json['paymentMethod'] ?? '',
      paymentStatus: json['paymentStatus'] ?? 'Pending',
      transactionDate: json['transactionDate'] != null ? DateTime.tryParse(json['transactionDate'].toString()) : null,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'bookingId': bookingId,
      'userId': userId,
      'walkInName': walkInName,
      'amount': amount,
      'paymentMethod': paymentMethod,
      'paymentStatus': paymentStatus,
      'transactionDate': transactionDate?.toIso8601String(),
    };
  }
}
