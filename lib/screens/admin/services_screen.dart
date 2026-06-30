import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../../widgets/admin_layout.dart';
import '../../services/audit_log_service.dart';

class ManageServicesScreen extends StatefulWidget {
  const ManageServicesScreen({super.key});

  @override
  State<ManageServicesScreen> createState() => _ManageServicesScreenState();
}

class _ManageServicesScreenState extends State<ManageServicesScreen> {
  final FirebaseFirestore _db = FirebaseFirestore.instance;
  final FirebaseAuth _auth = FirebaseAuth.instance;
  String? _adminCenterId;
  String? _userAvatarUrl;

  final List<String> _categories = [
    "basic_wash",
    "premium_wash",
    "interior_cleaning",
    "exterior_detailing",
    "waxing_polishing",
    "full_service_package",
  ];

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

  IconData _getIconForCategory(String category) {
    switch (category) {
      case 'interior_cleaning': return Icons.brush;
      case 'exterior_detailing': return Icons.layers;
      case 'waxing_polishing': return Icons.star;
      case 'full_service_package': return Icons.ac_unit;
      case 'premium_wash': return Icons.local_car_wash;
      case 'basic_wash':
      default:
        return Icons.local_car_wash;
    }
  }

  void _editService(String docId, Map<String, dynamic> currentData) {
    double price = (currentData["price"] ?? 0.0).toDouble();
    int duration = currentData["estimatedDuration"] ?? 30;
    String name = currentData["serviceName"] ?? '';
    String desc = currentData["desc"] ?? '';
    String category = currentData["category"] ?? 'basic_wash';
    String availability = currentData["availabilityStatus"] ?? 'available';

    final formKey = GlobalKey<FormState>();

    showDialog(
      context: context,
      builder: (BuildContext context) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              backgroundColor: Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              title: Text("Edit Package: $name", style: const TextStyle(fontWeight: FontWeight.bold)),
              content: Form(
                key: formKey,
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      TextFormField(
                        initialValue: name,
                        decoration: const InputDecoration(labelText: "Service Name"),
                        onChanged: (val) => name = val,
                        validator: (val) => val!.isEmpty ? "Required" : null,
                      ),
                      const SizedBox(height: 12),
                      TextFormField(
                        initialValue: desc,
                        decoration: const InputDecoration(labelText: "Description"),
                        onChanged: (val) => desc = val,
                      ),
                      const SizedBox(height: 12),
                      DropdownButtonFormField<String>(
                        value: _categories.contains(category) ? category : _categories.first,
                        decoration: const InputDecoration(labelText: "Category"),
                        items: _categories.map((cat) => DropdownMenuItem(value: cat, child: Text(cat))).toList(),
                        onChanged: (val) {
                          if (val != null) setDialogState(() => category = val);
                        },
                      ),
                      const SizedBox(height: 12),
                      DropdownButtonFormField<String>(
                        value: availability,
                        decoration: const InputDecoration(labelText: "Availability Status"),
                        items: const [
                          DropdownMenuItem(value: "available", child: Text("available")),
                          DropdownMenuItem(value: "unavailable", child: Text("unavailable")),
                        ],
                        onChanged: (val) {
                          if (val != null) setDialogState(() => availability = val);
                        },
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Expanded(
                            child: TextFormField(
                              initialValue: price.toString(),
                              keyboardType: const TextInputType.numberWithOptions(decimal: true),
                              decoration: const InputDecoration(labelText: "Price (\$)", prefixText: "\$"),
                              validator: (value) => double.tryParse(value ?? '') == null ? "Invalid" : null,
                              onChanged: (val) {
                                if (double.tryParse(val) != null) price = double.parse(val);
                              },
                            ),
                          ),
                          const SizedBox(width: 16),
                          Expanded(
                            child: TextFormField(
                              initialValue: duration.toString(),
                              keyboardType: TextInputType.number,
                              decoration: const InputDecoration(labelText: "Duration", suffixText: " min"),
                              validator: (value) => int.tryParse(value ?? '') == null ? "Invalid" : null,
                              onChanged: (val) {
                                if (int.tryParse(val) != null) duration = int.parse(val);
                              },
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text("CANCEL", style: TextStyle(color: Color(0xFF64748B))),
                ),
                ElevatedButton(
                  onPressed: () async {
                    if (formKey.currentState!.validate()) {
                      try {
                        final originalPrice = (currentData["price"] ?? 0.0).toDouble();
                        await _db.collection('services').doc(docId).update({
                          "serviceName": name,
                          "price": price,
                          "estimatedDuration": duration,
                          "desc": desc,
                          "category": category,
                          "availabilityStatus": availability,
                        });

                        await AuditLogService.log(
                          action: 'service.update',
                          targetType: 'service',
                          targetId: docId,
                          centerId: _adminCenterId,
                          details: {
                            'serviceName': name,
                            'oldPrice': originalPrice,
                            'newPrice': price,
                            'availabilityStatus': availability,
                          },
                        );

                        if (mounted) {
                          Navigator.pop(context);
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(content: Text("Service '$name' updated."), backgroundColor: Colors.green),
                          );
                        }
                      } catch (e) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(content: Text("Error: $e"), backgroundColor: Colors.red),
                        );
                      }
                    }
                  },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF0F172A),
                    foregroundColor: Colors.white,
                  ),
                  child: const Text("SAVE CHANGES"),
                ),
              ],
            );
          },
        );
      },
    );
  }

  void _addNewService() {
    if (_adminCenterId == null) return;

    String name = '';
    double price = 0.0;
    int duration = 30;
    String desc = '';
    String category = 'basic_wash';
    final formKey = GlobalKey<FormState>();

    showDialog(
      context: context,
      builder: (BuildContext context) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              backgroundColor: Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              title: const Text("Add New Service", style: TextStyle(fontWeight: FontWeight.bold)),
              content: Form(
                key: formKey,
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      TextFormField(
                        decoration: const InputDecoration(labelText: "Service Name", hintText: "e.g. Express Shine"),
                        onChanged: (val) => name = val,
                        validator: (val) => val!.isEmpty ? "Required" : null,
                      ),
                      const SizedBox(height: 12),
                      TextFormField(
                        decoration: const InputDecoration(labelText: "Description", hintText: "e.g. High pressure wash"),
                        onChanged: (val) => desc = val,
                      ),
                      const SizedBox(height: 12),
                      DropdownButtonFormField<String>(
                        value: category,
                        decoration: const InputDecoration(labelText: "Category"),
                        items: _categories.map((cat) => DropdownMenuItem(value: cat, child: Text(cat))).toList(),
                        onChanged: (val) {
                          if (val != null) setDialogState(() => category = val);
                        },
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Expanded(
                            child: TextFormField(
                              decoration: const InputDecoration(labelText: "Price (\$)", prefixText: "\$"),
                              keyboardType: TextInputType.number,
                              validator: (val) => double.tryParse(val ?? '') == null ? "Invalid" : null,
                              onChanged: (val) => price = double.tryParse(val) ?? 0.0,
                            ),
                          ),
                          const SizedBox(width: 16),
                          Expanded(
                            child: TextFormField(
                              decoration: const InputDecoration(labelText: "Duration", suffixText: " min"),
                              keyboardType: TextInputType.number,
                              validator: (val) => int.tryParse(val ?? '') == null ? "Invalid" : null,
                              onChanged: (val) => duration = int.tryParse(val) ?? 30,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text("CANCEL", style: TextStyle(color: Color(0xFF64748B))),
                ),
                ElevatedButton(
                  onPressed: () async {
                    if (formKey.currentState!.validate()) {
                      try {
                        final newServiceRef = await _db.collection('services').add({
                          "centerId": _adminCenterId,
                          "serviceName": name,
                          "price": price,
                          "estimatedDuration": duration,
                          "desc": desc,
                          "category": category,
                          "availabilityStatus": "available",
                        });

                        await AuditLogService.log(
                          action: 'service.create',
                          targetType: 'service',
                          targetId: newServiceRef.id,
                          centerId: _adminCenterId,
                          details: {'serviceName': name, 'price': price},
                        );

                        if (mounted) {
                          Navigator.pop(context);
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(content: Text("Service '$name' created."), backgroundColor: Colors.green),
                          );
                        }
                      } catch (e) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(content: Text("Error: $e"), backgroundColor: Colors.red),
                        );
                      }
                    }
                  },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF0F172A),
                    foregroundColor: Colors.white,
                  ),
                  child: const Text("CREATE SERVICE"),
                ),
              ],
            );
          },
        );
      },
    );
  }

  void _toggleAvailability(String docId, String currentStatus, {String? serviceName}) async {
    String newStatus = currentStatus == 'available' ? 'unavailable' : 'available';
    try {
      await _db.collection('services').doc(docId).update({
        "availabilityStatus": newStatus,
      });

      await AuditLogService.log(
        action: newStatus == 'available' ? 'service.enable' : 'service.disable',
        targetType: 'service',
        targetId: docId,
        centerId: _adminCenterId,
        details: {if (serviceName != null) 'serviceName': serviceName},
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text("Error: $e")));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return AdminLayout(
      currentRoute: '/admin/services',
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
                      _buildServicesStream(),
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
          const Expanded(child: SizedBox()),
          Row(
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
            Text("Service Package Configuration", style: TextStyle(fontSize: 26, fontWeight: FontWeight.bold, color: Color(0xFF0F172A))),
            SizedBox(height: 6),
            Text(
              "Configure wash and detailing service packages, base duration estimates, and category classifications.",
              style: TextStyle(fontSize: 13, color: Color(0xFF64748B)),
            ),
          ],
        ),
        ElevatedButton.icon(
          onPressed: _addNewService,
          icon: const Icon(Icons.add, size: 16),
          label: const Text("CREATE SERVICE DOCUMENT", style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, letterSpacing: 0.5)),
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

  Widget _buildServicesStream() {
    return StreamBuilder<QuerySnapshot>(
      stream: _db.collection('services').where('centerId', isEqualTo: _adminCenterId).snapshots(),
      builder: (context, snapshot) {
        if (snapshot.hasError) return Center(child: Text("Error: ${snapshot.error}"));
        if (snapshot.connectionState == ConnectionState.waiting) return const Center(child: CircularProgressIndicator());

        final docs = snapshot.data!.docs;

        if (docs.isEmpty) {
          return const Padding(
            padding: EdgeInsets.all(40.0),
            child: Center(
              child: Text("No services created yet. Click 'CREATE SERVICE DOCUMENT' to add one.", style: TextStyle(color: Color(0xFF64748B))),
            ),
          );
        }

        return LayoutBuilder(
          builder: (context, constraints) {
            double width = constraints.maxWidth;
            int crossAxisCount = width > 1000 ? 3 : (width > 600 ? 2 : 1);
            return GridView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: docs.length,
              gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: crossAxisCount,
                crossAxisSpacing: 20,
                mainAxisSpacing: 20,
                mainAxisExtent: 220,
              ),
              itemBuilder: (context, index) {
                final doc = docs[index];
                final svc = doc.data() as Map<String, dynamic>;
                final bool isAvailable = svc["availabilityStatus"] == "available";

                return Container(
                  padding: const EdgeInsets.all(24),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: const Color(0xFFE2E8F0)),
                    boxShadow: [
                      BoxShadow(color: Colors.black.withOpacity(0.02), blurRadius: 10, offset: const Offset(0, 4)),
                    ],
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Container(
                            padding: const EdgeInsets.all(8),
                            decoration: BoxDecoration(
                              color: const Color(0xFF38BDF8).withOpacity(0.1),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Icon(
                              _getIconForCategory(svc["category"] ?? ''),
                              color: const Color(0xFF0284C7),
                              size: 20,
                            ),
                          ),
                          Switch(
                            value: isAvailable,
                            activeColor: const Color(0xFF10B981),
                            inactiveThumbColor: const Color(0xFF94A3B8),
                            onChanged: (bool checked) => _toggleAvailability(
                              doc.id,
                              svc["availabilityStatus"],
                              serviceName: svc["serviceName"],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  svc["serviceName"] ?? 'Unnamed Service',
                                  style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: Color(0xFF0F172A)),
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                decoration: BoxDecoration(
                                  color: const Color(0xFFF1F5F9),
                                  borderRadius: BorderRadius.circular(4),
                                ),
                                child: Text(
                                  svc["category"] ?? 'unknown',
                                  style: const TextStyle(fontSize: 9, fontWeight: FontWeight.bold, color: Color(0xFF475569)),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          Text(
                            svc["desc"] ?? '',
                            style: const TextStyle(fontSize: 12, color: Color(0xFF64748B), height: 1.4),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Row(
                            children: [
                              Text(
                                "\$${(svc['price'] ?? 0.0).toStringAsFixed(2)}",
                                style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold, color: Color(0xFF0F172A)),
                              ),
                              const SizedBox(width: 8),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                decoration: BoxDecoration(
                                  color: const Color(0xFFE0F2FE),
                                  borderRadius: BorderRadius.circular(4),
                                ),
                                child: Row(
                                  children: [
                                    const Icon(Icons.timer_outlined, size: 12, color: Color(0xFF0369A1)),
                                    const SizedBox(width: 4),
                                    Text(
                                      "${svc['estimatedDuration'] ?? 0} min",
                                      style: const TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Color(0xFF0369A1)),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                          TextButton.icon(
                            onPressed: () => _editService(doc.id, svc),
                            icon: const Icon(Icons.edit_outlined, size: 14, color: Color(0xFF0284C7)),
                            label: const Text("Edit", style: TextStyle(fontSize: 12, color: Color(0xFF0284C7), fontWeight: FontWeight.bold)),
                          ),
                        ],
                      ),
                    ],
                  ),
                );
              },
            );
          },
        );
      }
    );
  }
}
