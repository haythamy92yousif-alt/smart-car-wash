class UserModel {
  final String userId;
  final String fullName;
  final String email;
  final String? phoneNumber;
  final String role; // 'customer', 'staff', 'admin', 'moderator'
  final String? profileImage;
  final DateTime? createdAt;
  final DateTime? lastLogin;
  final String? centerId; // Used for staff and admin
  final String status; // 'active', 'inactive'

  UserModel({
    required this.userId,
    required this.fullName,
    required this.email,
    this.phoneNumber,
    required this.role,
    this.profileImage,
    this.createdAt,
    this.lastLogin,
    this.centerId,
    this.status = 'active',
  });

  factory UserModel.fromJson(Map<String, dynamic> json, String documentId) {
    return UserModel(
      userId: documentId,
      fullName: json['fullName'] ?? '',
      email: json['email'] ?? '',
      phoneNumber: json['phoneNumber'],
      role: json['role'] ?? 'customer',
      profileImage: json['profileImage'],
      createdAt: json['createdAt'] != null ? DateTime.tryParse(json['createdAt'].toString()) : null,
      lastLogin: json['lastLogin'] != null ? DateTime.tryParse(json['lastLogin'].toString()) : null,
      centerId: json['centerId'],
      status: json['status'] ?? 'active',
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'fullName': fullName,
      'email': email,
      'phoneNumber': phoneNumber,
      'role': role,
      'profileImage': profileImage,
      'createdAt': createdAt?.toIso8601String(),
      'lastLogin': lastLogin?.toIso8601String(),
      'centerId': centerId,
      'status': status,
    };
  }
}
