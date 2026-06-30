class VehicleModel {
  final String vehicleId;
  final String ownerId;
  final String vehicleName;
  final String vehicleType;
  final String plateNumber;
  final String color;
  final DateTime? createdAt;

  VehicleModel({
    required this.vehicleId,
    required this.ownerId,
    required this.vehicleName,
    required this.vehicleType,
    required this.plateNumber,
    required this.color,
    this.createdAt,
  });

  factory VehicleModel.fromJson(Map<String, dynamic> json, String documentId) {
    return VehicleModel(
      vehicleId: documentId,
      ownerId: json['ownerId'] ?? '',
      vehicleName: json['vehicleName'] ?? '',
      vehicleType: json['vehicleType'] ?? '',
      plateNumber: json['plateNumber'] ?? '',
      color: json['color'] ?? '',
      createdAt: json['createdAt'] != null ? DateTime.tryParse(json['createdAt'].toString()) : null,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'ownerId': ownerId,
      'vehicleName': vehicleName,
      'vehicleType': vehicleType,
      'plateNumber': plateNumber,
      'color': color,
      'createdAt': createdAt?.toIso8601String(),
    };
  }
}
