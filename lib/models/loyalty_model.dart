class LoyaltyModel {
  final String loyaltyId;
  final String userId;
  final int totalPoints;
  final int redeemedPoints;
  final int availablePoints;
  final DateTime? lastUpdated;

  LoyaltyModel({
    required this.loyaltyId,
    required this.userId,
    required this.totalPoints,
    required this.redeemedPoints,
    required this.availablePoints,
    this.lastUpdated,
  });

  factory LoyaltyModel.fromJson(Map<String, dynamic> json, String documentId) {
    return LoyaltyModel(
      loyaltyId: documentId,
      userId: json['userId'] ?? '',
      totalPoints: json['totalPoints'] ?? 0,
      redeemedPoints: json['redeemedPoints'] ?? 0,
      availablePoints: json['availablePoints'] ?? 0,
      lastUpdated: json['lastUpdated'] != null ? DateTime.tryParse(json['lastUpdated'].toString()) : null,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'userId': userId,
      'totalPoints': totalPoints,
      'redeemedPoints': redeemedPoints,
      'availablePoints': availablePoints,
      'lastUpdated': lastUpdated?.toIso8601String(),
    };
  }
}
