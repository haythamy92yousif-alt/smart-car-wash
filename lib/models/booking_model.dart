class BookingModel {
  final String bookingId;
  final String? customerId; // Nullable for walk-in
  final String centerId;
  final String serviceId;
  final String? vehicleId; // Nullable for walk-in
  
  // Walk-in specific fields
  final bool isWalkIn;
  final String? walkInName;
  final String? walkInPlate;

  final String bookingDate; // YYYY-MM-DD
  final String bookingTime; // HH:MM
  final String bookingStatus; // Pending, Confirmed, Car Arrived, Washing, Ready, Completed, Cancelled
  final String paymentStatus; // Pending, Paid, Failed, Refunded
  final double totalAmount;
  final DateTime? createdAt;

  BookingModel({
    required this.bookingId,
    this.customerId,
    required this.centerId,
    required this.serviceId,
    this.vehicleId,
    this.isWalkIn = false,
    this.walkInName,
    this.walkInPlate,
    required this.bookingDate,
    required this.bookingTime,
    required this.bookingStatus,
    required this.paymentStatus,
    required this.totalAmount,
    this.createdAt,
  });

  factory BookingModel.fromJson(Map<String, dynamic> json, String documentId) {
    return BookingModel(
      bookingId: documentId,
      customerId: json['customerId'],
      centerId: json['centerId'] ?? '',
      serviceId: json['serviceId'] ?? '',
      vehicleId: json['vehicleId'],
      isWalkIn: json['isWalkIn'] ?? false,
      walkInName: json['walkInName'],
      walkInPlate: json['walkInPlate'],
      bookingDate: json['bookingDate'] ?? '',
      bookingTime: json['bookingTime'] ?? '',
      bookingStatus: json['bookingStatus'] ?? 'Pending',
      paymentStatus: json['paymentStatus'] ?? 'Pending',
      totalAmount: (json['totalAmount'] ?? 0.0).toDouble(),
      createdAt: json['createdAt'] != null ? DateTime.tryParse(json['createdAt'].toString()) : null,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'customerId': customerId,
      'centerId': centerId,
      'serviceId': serviceId,
      'vehicleId': vehicleId,
      'isWalkIn': isWalkIn,
      'walkInName': walkInName,
      'walkInPlate': walkInPlate,
      'bookingDate': bookingDate,
      'bookingTime': bookingTime,
      'bookingStatus': bookingStatus,
      'paymentStatus': paymentStatus,
      'totalAmount': totalAmount,
      'createdAt': createdAt?.toIso8601String(),
    };
  }
}
