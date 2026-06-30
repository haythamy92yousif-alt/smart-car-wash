class GuestUserModel {
  final String guestId;
  final String name;
  final String plateNumber;
  final String? phoneNumber;
  final DateTime? createdAt;

  GuestUserModel({
    required this.guestId,
    required this.name,
    required this.plateNumber,
    this.phoneNumber,
    this.createdAt,
  });

  factory GuestUserModel.fromJson(Map<String, dynamic> json, String documentId) {
    return GuestUserModel(
      guestId: documentId,
      name: json['name'] ?? '',
      plateNumber: json['plateNumber'] ?? '',
      phoneNumber: json['phoneNumber'],
      createdAt: json['createdAt'] != null ? DateTime.tryParse(json['createdAt'].toString()) : null,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'name': name,
      'plateNumber': plateNumber,
      'phoneNumber': phoneNumber,
      'createdAt': createdAt?.toIso8601String(),
    };
  }
}
