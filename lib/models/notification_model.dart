class NotificationModel {
  final String notificationId;
  final String userId;
  final String title;
  final String message;
  final String notificationType; // 'booking', 'promotion', 'reminder'
  final bool readStatus;
  final DateTime? createdAt;

  NotificationModel({
    required this.notificationId,
    required this.userId,
    required this.title,
    required this.message,
    required this.notificationType,
    this.readStatus = false,
    this.createdAt,
  });

  factory NotificationModel.fromJson(Map<String, dynamic> json, String documentId) {
    return NotificationModel(
      notificationId: documentId,
      userId: json['userId'] ?? '',
      title: json['title'] ?? '',
      message: json['message'] ?? '',
      notificationType: json['notificationType'] ?? '',
      readStatus: json['readStatus'] ?? false,
      createdAt: json['createdAt'] != null ? DateTime.tryParse(json['createdAt'].toString()) : null,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'userId': userId,
      'title': title,
      'message': message,
      'notificationType': notificationType,
      'readStatus': readStatus,
      'createdAt': createdAt?.toIso8601String(),
    };
  }
}
