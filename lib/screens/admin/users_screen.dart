import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import '../../widgets/admin_layout.dart';
import '../../models/user_model.dart';
import '../../services/audit_log_service.dart';

class ManageUsersScreen extends StatefulWidget {
  const ManageUsersScreen({super.key});

  @override
  State<ManageUsersScreen> createState() => _ManageUsersScreenState();
}

class _ManageUsersScreenState extends State<ManageUsersScreen> {
  final FirebaseFirestore _db = FirebaseFirestore.instance;
  final FirebaseAuth _auth = FirebaseAuth.instance;
  String _searchQuery = '';
  String? _adminCenterId;
  String? _userAvatarUrl;

  @override
  void initState() {
    super.initState();
    _fetchAdminData();
  }

  Future<void> _fetchAdminData() async {
    final user = _auth.currentUser;
    if (user != null) {
      final doc = await _db.collection('users').doc(user.uid).get();
      if (doc.exists && mounted) {
        setState(() {
          _adminCenterId = doc.data()?['centerId'];
          _userAvatarUrl = doc.data()?['photoUrl'];
        });
      }
    }
  }

  void _toggleUserStatus(String userId, bool currentStatus, {String? staffName, String? staffEmail}) async {
    try {
      await _db.collection('users').doc(userId).update({
        'isActive': !currentStatus,
      });

      await AuditLogService.log(
        action: currentStatus ? 'staff.suspend' : 'staff.activate',
        targetType: 'user',
        targetId: userId,
        centerId: _adminCenterId,
        details: {
          if (staffName != null) 'staffName': staffName,
          if (staffEmail != null) 'staffEmail': staffEmail,
        },
      );

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(!currentStatus ? "Account Activated" : "Account Suspended"),
            backgroundColor: !currentStatus ? const Color(0xFF16A34A) : const Color(0xFFDC2626),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text("Error: $e"), backgroundColor: Colors.red),
        );
      }
    }
  }

  void _addNewStaff() {
    if (_adminCenterId == null) return;

    final _formKey = GlobalKey<FormState>();
    String newName = '';
    String newEmail = '';
    String newPhone = '';
    String newPassword = '';
    bool isLoading = false;

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (BuildContext context) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              backgroundColor: Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              title: const Text(
                "Add New Staff",
                style: TextStyle(fontWeight: FontWeight.bold, color: Color(0xFF0F172A)),
              ),
              content: SingleChildScrollView(
                child: Form(
                  key: _formKey,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      TextFormField(
                        decoration: const InputDecoration(labelText: "Full Name", border: OutlineInputBorder()),
                        validator: (val) => val!.isEmpty ? "Required" : null,
                        onSaved: (val) => newName = val!,
                      ),
                      const SizedBox(height: 12),
                      TextFormField(
                        decoration: const InputDecoration(labelText: "Email Address", border: OutlineInputBorder()),
                        validator: (val) => val!.isEmpty ? "Required" : null,
                        onSaved: (val) => newEmail = val!,
                      ),
                      const SizedBox(height: 12),
                      TextFormField(
                        decoration: const InputDecoration(labelText: "Phone Number", border: OutlineInputBorder()),
                        validator: (val) => val!.isEmpty ? "Required" : null,
                        onSaved: (val) => newPhone = val!,
                      ),
                      const SizedBox(height: 12),
                      TextFormField(
                        decoration: const InputDecoration(labelText: "Password", border: OutlineInputBorder()),
                        obscureText: true,
                        validator: (val) => val!.length < 6 ? "Min 6 characters" : null,
                        onSaved: (val) => newPassword = val!,
                      ),
                    ],
                  ),
                ),
              ),
              actions: [
                TextButton(
                  onPressed: isLoading ? null : () => Navigator.pop(context),
                  child: const Text("CANCEL", style: TextStyle(color: Color(0xFF64748B))),
                ),
                ElevatedButton(
                  onPressed: isLoading
                      ? null
                      : () async {
                          if (_formKey.currentState!.validate()) {
                            _formKey.currentState!.save();
                            setDialogState(() => isLoading = true);

                            try {
                              FirebaseApp tempApp = await Firebase.initializeApp(
                                name: 'tempStaffRegistration',
                                options: Firebase.app().options,
                              );
                              
                              final tempAuth = FirebaseAuth.instanceFor(app: tempApp);
                              await tempAuth.setPersistence(Persistence.NONE);
                              
                              UserCredential staffCred = await tempAuth.createUserWithEmailAndPassword(
                                email: newEmail, 
                                password: newPassword
                              );

                              if (staffCred.user != null) {
                                UserModel staffUser = UserModel(
                                  userId: staffCred.user!.uid,
                                  fullName: newName,
                                  email: newEmail,
                                  phoneNumber: newPhone,
                                  role: 'staff',
                                  centerId: _adminCenterId,
                                  createdAt: DateTime.now(),
                                );
                                
                                await _db.collection('users').doc(staffCred.user!.uid).set(staffUser.toJson());

                                await AuditLogService.log(
                                  action: 'staff.create',
                                  targetType: 'user',
                                  targetId: staffCred.user!.uid,
                                  centerId: _adminCenterId,
                                  details: {'staffName': newName, 'staffEmail': newEmail},
                                );
                              }

                              await tempApp.delete();

                              if (mounted) {
                                Navigator.pop(context);
                                ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(content: Text('Staff Account created successfully!'), backgroundColor: Colors.green),
                                );
                              }
                            } catch (e) {
                              setDialogState(() => isLoading = false);
                              if (mounted) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(content: Text('Error: $e'), backgroundColor: Colors.red),
                                );
                              }
                            }
                          }
                        },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF0F172A),
                    foregroundColor: Colors.white,
                  ),
                  child: isLoading ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white)) : const Text("CREATE STAFF"),
                ),
              ],
            );
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return AdminLayout(
      currentRoute: '/admin/users', // Kept route same so navigation doesn't break
      child: Column(
        children: [
          _buildTopBar(),
          Expanded(
            child: _adminCenterId == null 
              ? const Center(child: CircularProgressIndicator())
              : SingleChildScrollView(
                  padding: const EdgeInsets.all(32),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _buildHeader(),
                      const SizedBox(height: 28),
                      _buildUsersTableStream(),
                    ],
                  ),
                ),
          ),
        ],
      ),
    );
  }

  Widget _buildTopBar() {
    return Container(
      height: 56,
      color: Colors.white,
      padding: const EdgeInsets.symmetric(horizontal: 24),
      child: Row(
        children: [
          Expanded(
            child: Container(
              height: 36,
              decoration: BoxDecoration(
                color: const Color(0xFFF1F5F9),
                borderRadius: BorderRadius.circular(6),
                border: Border.all(color: const Color(0xFFE2E8F0)),
              ),
              child: Row(
                children: [
                  const SizedBox(width: 12),
                  const Icon(Icons.search, size: 16, color: Color(0xFF94A3B8)),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextField(
                      onChanged: (val) => setState(() => _searchQuery = val),
                      decoration: const InputDecoration(
                        hintText: "Search name, email, or phone number...",
                        hintStyle: TextStyle(color: Color(0xFF94A3B8), fontSize: 13),
                        border: InputBorder.none,
                        isDense: true,
                        contentPadding: EdgeInsets.symmetric(vertical: 8),
                      ),
                      style: const TextStyle(fontSize: 13, color: Color(0xFF0F172A)),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(width: 24),
          IconButton(
            icon: const Icon(Icons.notifications_none, color: Color(0xFF0F172A), size: 20),
            onPressed: () {},
          ),
          const SizedBox(width: 8),
          Container(
            decoration: BoxDecoration(
              color: const Color(0xFFE2E8F0),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  CircleAvatar(
                    radius: 14,
                    backgroundColor: const Color(0xFF0F172A),
                    backgroundImage: _userAvatarUrl != null && _userAvatarUrl!.isNotEmpty ? NetworkImage(_userAvatarUrl!) : null,
                    child: _userAvatarUrl == null || _userAvatarUrl!.isEmpty ? const Icon(Icons.person, color: Colors.white, size: 16) : null,
                  ),
                  const SizedBox(width: 8),
                  const Text("Admin User", style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Color(0xFF0F172A))),
                ],
              ),
            ),
          ),
          const SizedBox(width: 8),
        ],
      ),
    );
  }

  Widget _buildHeader() {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        const Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              "Manage Staff",
              style: TextStyle(fontSize: 26, fontWeight: FontWeight.bold, color: Color(0xFF0F172A)),
            ),
            SizedBox(height: 6),
            Text(
              "Query, add, edit, and configure details and status for your center's staff.",
              style: TextStyle(fontSize: 13, color: Color(0xFF64748B)),
            ),
          ],
        ),
        ElevatedButton.icon(
          onPressed: _addNewStaff,
          icon: const Icon(Icons.add, size: 16),
          label: const Text("CREATE STAFF", style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, letterSpacing: 0.5)),
          style: ElevatedButton.styleFrom(
            backgroundColor: const Color(0xFF0F172A),
            foregroundColor: Colors.white,
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
            elevation: 0,
          ),
        ),
      ],
    );
  }

  Widget _buildUsersTableStream() {
    return StreamBuilder<QuerySnapshot>(
      stream: _db.collection('users')
          .where('role', isEqualTo: 'staff')
          .where('centerId', isEqualTo: _adminCenterId)
          .snapshots(),
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return Center(child: Text("Error: ${snapshot.error}"));
        }
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }

        final docs = snapshot.data!.docs.where((doc) {
          final data = doc.data() as Map<String, dynamic>;
          if (_searchQuery.isEmpty) return true;
          final q = _searchQuery.toLowerCase();
          final name = (data['fullName'] ?? '').toString().toLowerCase();
          final email = (data['email'] ?? '').toString().toLowerCase();
          final phone = (data['phoneNumber'] ?? '').toString().toLowerCase();
          return name.contains(q) || email.contains(q) || phone.contains(q);
        }).toList();

        return Container(
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: const Color(0xFFE2E8F0)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                color: const Color(0xFFF8FAFC),
                padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
                child: const Row(
                  children: [
                    Expanded(flex: 3, child: _TableHeader("FULL NAME & EMAIL")),
                    Expanded(flex: 2, child: _TableHeader("PHONE NUMBER")),
                    Expanded(flex: 2, child: _TableHeader("CREATED AT")),
                    Expanded(flex: 2, child: _TableHeader("STATUS")),
                    Expanded(
                      flex: 2,
                      child: Align(
                        alignment: Alignment.centerRight,
                        child: _TableHeader("ACTIONS"),
                      ),
                    ),
                  ],
                ),
              ),
              const Divider(height: 1, color: Color(0xFFE2E8F0)),
              docs.isEmpty
                  ? const Padding(
                      padding: EdgeInsets.all(40),
                      child: Center(
                        child: Text("No staff found.", style: TextStyle(color: Color(0xFF64748B), fontSize: 14)),
                      ),
                    )
                  : ListView.separated(
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      itemCount: docs.length,
                      separatorBuilder: (context, index) => const Divider(height: 1, color: Color(0xFFF1F5F9)),
                      itemBuilder: (context, index) {
                        final data = docs[index].data() as Map<String, dynamic>;
                        final docId = docs[index].id;
                        final bool isActive = data['isActive'] ?? true;
                        final Color roleColor = const Color(0xFF0D9488); // Staff teal color
                        
                        String formattedDate = "Unknown";
                        if (data['createdAt'] != null) {
                          DateTime? date;
                          if (data['createdAt'] is Timestamp) {
                            date = (data['createdAt'] as Timestamp).toDate();
                          } else if (data['createdAt'] is String) {
                            date = DateTime.tryParse(data['createdAt']);
                          }
                          if (date != null) {
                            const months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
                            formattedDate = '${months[date.month - 1]} ${date.day}, ${date.year}';
                          }
                        }

                        return Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
                          child: Row(
                            children: [
                              Expanded(
                                flex: 3,
                                child: Row(
                                  children: [
                                    CircleAvatar(
                                      radius: 18,
                                      backgroundColor: roleColor.withOpacity(0.1),
                                      child: Text(
                                        (data['fullName'] ?? '?')[0].toUpperCase(),
                                        style: TextStyle(fontWeight: FontWeight.bold, color: roleColor, fontSize: 14),
                                      ),
                                    ),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            data['fullName'] ?? 'Unknown',
                                            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: Color(0xFF0F172A)),
                                          ),
                                          const SizedBox(height: 2),
                                          Text(
                                            data['email'] ?? 'No email',
                                            style: const TextStyle(fontSize: 11, color: Color(0xFF64748B)),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              Expanded(
                                flex: 2,
                                child: Text(data['phoneNumber'] ?? 'N/A', style: const TextStyle(fontSize: 13, color: Color(0xFF475569))),
                              ),
                              Expanded(
                                flex: 2,
                                child: Text(formattedDate, style: const TextStyle(fontSize: 13, color: Color(0xFF475569))),
                              ),
                              Expanded(
                                flex: 2,
                                child: Row(
                                  children: [
                                    Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                      decoration: BoxDecoration(
                                        color: isActive ? const Color(0xFFDCFCE7) : const Color(0xFFFEE2E2),
                                        borderRadius: BorderRadius.circular(12),
                                      ),
                                      child: Text(
                                        isActive ? "Active" : "Suspended",
                                        style: TextStyle(
                                          fontSize: 10,
                                          fontWeight: FontWeight.bold,
                                          color: isActive ? const Color(0xFF166534) : const Color(0xFFDC2626),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              Expanded(
                                flex: 2,
                                child: Row(
                                  mainAxisAlignment: MainAxisAlignment.end,
                                  children: [
                                    IconButton(
                                      icon: const Icon(Icons.edit_outlined, size: 18, color: Color(0xFF64748B)),
                                      onPressed: () {
                                        // Edit logic if needed
                                      },
                                    ),
                                    IconButton(
                                      icon: Icon(
                                        isActive ? Icons.block : Icons.check_circle_outline,
                                        size: 18,
                                        color: isActive ? const Color(0xFFDC2626) : const Color(0xFF16A34A),
                                      ),
                                      onPressed: () => _toggleUserStatus(
                                        docId,
                                        isActive,
                                        staffName: data['fullName'],
                                        staffEmail: data['email'],
                                      ),
                                      tooltip: isActive ? "Suspend Staff" : "Activate Staff",
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        );
                      },
                    ),
            ],
          ),
        );
      }
    );
  }
}

class _TableHeader extends StatelessWidget {
  final String title;
  const _TableHeader(this.title);

  @override
  Widget build(BuildContext context) {
    return Text(
      title,
      style: const TextStyle(
        fontSize: 11,
        fontWeight: FontWeight.bold,
        color: Color(0xFF64748B),
        letterSpacing: 0.5,
      ),
    );
  }
}
