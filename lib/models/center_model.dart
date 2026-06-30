class CenterModel {
  final String centerId;
  final String centerName;
  final String address;
  final String contactNumber;
  final String operatingHours;
  final String centerStatus; // 'Active', 'Inactive', 'Under Maintenance'
  final DateTime? createdAt;

  CenterModel({
    required this.centerId,
    required this.centerName,
    required this.address,
    required this.contactNumber,
    required this.operatingHours,
    this.centerStatus = 'Active',
    this.createdAt,
  });

  factory CenterModel.fromJson(Map<String, dynamic> json, String documentId) {
    return CenterModel(
      centerId: documentId,
      centerName: json['centerName'] ?? '',
      address: json['address'] ?? '',
      contactNumber: json['contactNumber'] ?? '',
      operatingHours: json['operatingHours'] ?? '',
      centerStatus: json['centerStatus'] ?? 'Active',
      createdAt: json['createdAt'] != null ? DateTime.tryParse(json['createdAt'].toString()) : null,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'centerName': centerName,
      'address': address,
      'contactNumber': contactNumber,
      'operatingHours': operatingHours,
      'centerStatus': centerStatus,
      'createdAt': createdAt?.toIso8601String(),
    };
  }
}
