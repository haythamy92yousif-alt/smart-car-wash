class ServiceModel {
  final String serviceId;
  final String serviceName;
  final String description;
  final double price;
  final int estimatedDurationMinutes;
  final String category;
  final bool availabilityStatus;

  ServiceModel({
    required this.serviceId,
    required this.serviceName,
    required this.description,
    required this.price,
    required this.estimatedDurationMinutes,
    required this.category,
    this.availabilityStatus = true,
  });

  factory ServiceModel.fromJson(Map<String, dynamic> json, String documentId) {
    return ServiceModel(
      serviceId: documentId,
      serviceName: json['serviceName'] ?? '',
      description: json['description'] ?? '',
      price: (json['price'] ?? 0.0).toDouble(),
      estimatedDurationMinutes: json['estimatedDurationMinutes'] ?? 0,
      category: json['category'] ?? '',
      availabilityStatus: json['availabilityStatus'] ?? true,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'serviceName': serviceName,
      'description': description,
      'price': price,
      'estimatedDurationMinutes': estimatedDurationMinutes,
      'category': category,
      'availabilityStatus': availabilityStatus,
    };
  }
}
