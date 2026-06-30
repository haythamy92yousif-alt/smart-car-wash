import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import '../../widgets/moderator_layout.dart';
import '../../models/center_model.dart';
import '../../models/user_model.dart';
import '../../services/audit_log_service.dart';

class CentersScreen extends StatefulWidget {
  const CentersScreen({super.key});

  @override
  State<CentersScreen> createState() => _CentersScreenState();
}

class _CentersScreenState extends State<CentersScreen> {
  final FirebaseFirestore _db = FirebaseFirestore.instance;

  void _showAddCenterDialog() {
    final _formKey = GlobalKey<FormState>();
    String centerName = '';
    String address = '';
    String phone = '';
    int totalBays = 4;
    String managerName = '';
    String adminEmail = '';
    String adminPassword = '';
    bool isLoading = false;

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setState) {
            return AlertDialog(
              title: const Text('Register New Center'),
              content: SizedBox(
                width: 500,
                child: SingleChildScrollView(
                  child: Form(
                    key: _formKey,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Text("Center Details", style: TextStyle(fontWeight: FontWeight.bold)),
                        const SizedBox(height: 10),
                        TextFormField(
                          decoration: const InputDecoration(labelText: 'Center Name', border: OutlineInputBorder()),
                          validator: (val) => val!.isEmpty ? 'Required' : null,
                          onSaved: (val) => centerName = val!,
                        ),
                        const SizedBox(height: 10),
                        TextFormField(
                          decoration: const InputDecoration(labelText: 'Address', border: OutlineInputBorder()),
                          validator: (val) => val!.isEmpty ? 'Required' : null,
                          onSaved: (val) => address = val!,
                        ),
                        const SizedBox(height: 10),
                        Row(
                          children: [
                            Expanded(
                              child: TextFormField(
                                decoration: const InputDecoration(labelText: 'Phone Number', border: OutlineInputBorder()),
                                validator: (val) => val!.isEmpty ? 'Required' : null,
                                onSaved: (val) => phone = val!,
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: TextFormField(
                                decoration: const InputDecoration(labelText: 'Total Bays', border: OutlineInputBorder()),
                                keyboardType: TextInputType.number,
                                initialValue: '4',
                                validator: (val) => val!.isEmpty ? 'Required' : null,
                                onSaved: (val) => totalBays = int.tryParse(val!) ?? 4,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 20),
                        const Divider(),
                        const SizedBox(height: 10),
                        const Text("Admin (Center Owner) Account", style: TextStyle(fontWeight: FontWeight.bold)),
                        const SizedBox(height: 10),
                        TextFormField(
                          decoration: const InputDecoration(labelText: 'Manager Full Name', border: OutlineInputBorder()),
                          validator: (val) => val!.isEmpty ? 'Required' : null,
                          onSaved: (val) => managerName = val!,
                        ),
                        const SizedBox(height: 10),
                        TextFormField(
                          decoration: const InputDecoration(labelText: 'Admin Email', border: OutlineInputBorder()),
                          validator: (val) => val!.isEmpty ? 'Required' : null,
                          onSaved: (val) => adminEmail = val!,
                        ),
                        const SizedBox(height: 10),
                        TextFormField(
                          decoration: const InputDecoration(labelText: 'Admin Password', border: OutlineInputBorder()),
                          obscureText: true,
                          validator: (val) => val!.length < 6 ? 'Min 6 chars' : null,
                          onSaved: (val) => adminPassword = val!,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              actions: [
                TextButton(
                  onPressed: isLoading ? null : () => Navigator.pop(context),
                  child: const Text('Cancel'),
                ),
                ElevatedButton(
                  onPressed: isLoading
                      ? null
                      : () async {
                          if (_formKey.currentState!.validate()) {
                            _formKey.currentState!.save();
                            setState(() => isLoading = true);

                            try {
                              // 1. Create Center in Firestore
                              DocumentReference centerRef = await _db.collection('car_wash_centers').add({
                                'centerName': centerName,
                                'address': address,
                                'contactNumber': phone,
                                'operatingHours': '9 AM - 6 PM',
                                'centerStatus': 'Online',
                                'manager': managerName,
                                'totalBays': totalBays,
                                'activeBays': 0, // Default to 0 initially
                                'rating': 5.0, // Default rating
                                'totalBookings': 0, // Default
                                'createdAt': FieldValue.serverTimestamp(),
                              });

                              // 2. Create Admin Account using Secondary Firebase App
                              // This prevents logging out the Moderator
                              FirebaseApp tempApp = await Firebase.initializeApp(
                                name: 'tempAdminRegistration',
                                options: Firebase.app().options,
                              );
                              
                              final tempAuth = FirebaseAuth.instanceFor(app: tempApp);
                              await tempAuth.setPersistence(Persistence.NONE);
                              
                              UserCredential adminCred = await tempAuth
                                  .createUserWithEmailAndPassword(email: adminEmail, password: adminPassword);

                              if (adminCred.user != null) {
                                UserModel adminUser = UserModel(
                                  userId: adminCred.user!.uid,
                                  fullName: managerName,
                                  email: adminEmail,
                                  phoneNumber: phone,
                                  role: 'admin',
                                  centerId: centerRef.id,
                                  createdAt: DateTime.now(),
                                );
                                
                                await _db.collection('users').doc(adminCred.user!.uid).set(adminUser.toJson());

                                await AuditLogService.log(
                                  action: 'center.create',
                                  targetType: 'center',
                                  targetId: centerRef.id,
                                  centerId: centerRef.id,
                                  details: {
                                    'centerName': centerName,
                                    'adminEmail': adminEmail,
                                    'adminUserId': adminCred.user!.uid,
                                  },
                                );
                              }

                              await tempApp.delete();

                              Navigator.pop(context);
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(content: Text('Center and Admin Account created successfully!')),
                              );
                            } catch (e) {
                              setState(() => isLoading = false);
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(content: Text('Error: $e')),
                              );
                            }
                          }
                        },
                  child: isLoading ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)) : const Text('Register Center'),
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
    return ModeratorLayout(
      currentRoute: '/mod/centers',
      child: StreamBuilder<QuerySnapshot>(
        stream: _db.collection('car_wash_centers').snapshots(),
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return Center(child: Text('Error: ${snapshot.error}'));
          }
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }

          final List<DocumentSnapshot> docs = snapshot.data!.docs;
          
          int onlineCount = 0;
          int maintenanceCount = 0;
          int totalBaysCount = 0;

          for (var doc in docs) {
            final data = doc.data() as Map<String, dynamic>;
            if (data['centerStatus'] == 'Online') onlineCount++;
            if (data['centerStatus'] == 'Maintenance') maintenanceCount++;
            totalBaysCount += (data['totalBays'] as int?) ?? 0;
          }

          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Top bar
              Container(
                height: 56,
                color: Colors.white,
                padding: const EdgeInsets.symmetric(horizontal: 24),
                child: Row(
                  children: [
                    const Icon(Icons.store_outlined, size: 18, color: Color(0xFF0EA5E9)),
                    const SizedBox(width: 10),
                    const Text(
                      'Manage Centers',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                        color: Color(0xFF0F172A),
                      ),
                    ),
                    const Spacer(),
                    ElevatedButton.icon(
                      onPressed: _showAddCenterDialog,
                      icon: const Icon(Icons.add, size: 16),
                      label: const Text('Add Center'),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF6366F1),
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                        textStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                        elevation: 0,
                      ),
                    ),
                    const SizedBox(width: 16),
                  ],
                ),
              ),
              const Divider(height: 1, color: Color(0xFFE2E8F0)),
              // Summary chips
              Container(
                color: const Color(0xFFF8FAFC),
                padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
                child: Row(
                  children: [
                    _buildSummaryChip('Total Centers', '${docs.length}', const Color(0xFF6366F1)),
                    const SizedBox(width: 12),
                    _buildSummaryChip('Online', '$onlineCount', const Color(0xFF10B981)),
                    const SizedBox(width: 12),
                    _buildSummaryChip('Maintenance', '$maintenanceCount', const Color(0xFFF59E0B)),
                    const SizedBox(width: 12),
                    _buildSummaryChip('Total Bays', '$totalBaysCount', const Color(0xFF0EA5E9)),
                  ],
                ),
              ),
              const Divider(height: 1, color: Color(0xFFE2E8F0)),
              // Center cards grid
              Expanded(
                child: docs.isEmpty 
                  ? const Center(child: Text("No centers found. Add one!"))
                  : SingleChildScrollView(
                  padding: const EdgeInsets.all(24),
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      final crossAxisCount = constraints.maxWidth > 1000 ? 3 : 2;
                      return GridView.builder(
                        shrinkWrap: true,
                        physics: const NeverScrollableScrollPhysics(),
                        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: crossAxisCount,
                          crossAxisSpacing: 16,
                          mainAxisSpacing: 16,
                          mainAxisExtent: 230,
                        ),
                        itemCount: docs.length,
                        itemBuilder: (context, index) {
                          final data = docs[index].data() as Map<String, dynamic>;
                          return _buildCenterCard(docs[index].id, data);
                        },
                      );
                    },
                  ),
                ),
              ),
            ],
          );
        }
      ),
    );
  }

  Widget _buildSummaryChip(String label, String value, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
      decoration: BoxDecoration(
        color: color.withOpacity(0.08),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: color.withOpacity(0.2)),
      ),
      child: Row(
        children: [
          Text(
            value,
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: color),
          ),
          const SizedBox(width: 8),
          Text(
            label,
            style: TextStyle(fontSize: 11, fontWeight: FontWeight.w500, color: color.withOpacity(0.8)),
          ),
        ],
      ),
    );
  }

  Widget _buildCenterCard(String docId, Map<String, dynamic> center) {
    final bool isOnline = center['centerStatus'] == 'Online';
    final int activeBays = (center['activeBays'] as int?) ?? 0;
    final int totalBays = (center['totalBays'] as int?) ?? 1;
    final double loadFactor = totalBays == 0 ? 0 : activeBays / totalBays;
    Color loadColor = loadFactor > 0.8
        ? const Color(0xFFEF4444)
        : loadFactor > 0.5
            ? const Color(0xFFF59E0B)
            : const Color(0xFF10B981);

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: isOnline ? const Color(0xFFE2E8F0) : const Color(0xFFFEF3C7),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.02),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Text(
                  center['centerName'] ?? 'Unknown',
                  style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: Color(0xFF0F172A)),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: isOnline ? const Color(0xFFDCFCE7) : const Color(0xFFFEF3C7),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  center['centerStatus'] ?? 'Offline',
                  style: TextStyle(
                    fontSize: 9,
                    fontWeight: FontWeight.bold,
                    color: isOnline ? const Color(0xFF166534) : const Color(0xFFD97706),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              const Icon(Icons.location_on_outlined, size: 12, color: Color(0xFF94A3B8)),
              const SizedBox(width: 4),
              Expanded(
                child: Text(
                  center['address'] ?? 'Unknown Address',
                  style: const TextStyle(fontSize: 11, color: Color(0xFF94A3B8)),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              _infoBox(Icons.person_outline, 'MANAGER', center['manager'] ?? 'Not set'),
              const SizedBox(width: 10),
              _infoBox(Icons.phone_outlined, 'PHONE', center['contactNumber'] ?? 'Not set'),
            ],
          ),
          const SizedBox(height: 14),
          // Bay load bar
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'Bay Utilisation',
                style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Color(0xFF64748B), letterSpacing: 0.5),
              ),
              Text(
                '$activeBays / $totalBays active',
                style: const TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Color(0xFF334155)),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Stack(children: [
            Container(
              height: 6,
              decoration: BoxDecoration(color: const Color(0xFFE2E8F0), borderRadius: BorderRadius.circular(3)),
            ),
            FractionallySizedBox(
              widthFactor: loadFactor > 1 ? 1 : loadFactor,
              child: Container(
                height: 6,
                decoration: BoxDecoration(color: loadColor, borderRadius: BorderRadius.circular(3)),
              ),
            ),
          ]),
          const SizedBox(height: 14),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(children: [
                const Icon(Icons.star, size: 13, color: Color(0xFFFBBF24)),
                const SizedBox(width: 4),
                Text(
                  '${center['rating'] ?? 5.0}',
                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Color(0xFF0F172A)),
                ),
                const SizedBox(width: 4),
                Text(
                  '(${center['totalBookings'] ?? 0} bookings)',
                  style: const TextStyle(fontSize: 10, color: Color(0xFF94A3B8)),
                ),
              ]),
              TextButton(
                onPressed: () {
                  // TODO: Edit center
                },
                style: TextButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  minimumSize: Size.zero,
                ),
                child: const Text(
                  'Edit',
                  style: TextStyle(fontSize: 11, color: Color(0xFF6366F1), fontWeight: FontWeight.w600),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _infoBox(IconData icon, String label, String value) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        decoration: BoxDecoration(
          color: const Color(0xFFF8FAFC),
          borderRadius: BorderRadius.circular(6),
          border: Border.all(color: const Color(0xFFE2E8F0)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label,
                style: const TextStyle(fontSize: 8, fontWeight: FontWeight.bold, color: Color(0xFF94A3B8), letterSpacing: 0.5)),
            const SizedBox(height: 3),
            Text(value,
                style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: Color(0xFF334155)),
                overflow: TextOverflow.ellipsis),
          ],
        ),
      ),
    );
  }
}
