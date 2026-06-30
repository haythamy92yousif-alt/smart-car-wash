import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:image_picker/image_picker.dart';
import 'dart:convert';
import 'dart:typed_data';
import '../../widgets/dashboard_layout.dart';
import '../../widgets/top_profile_bar.dart';

class MyVehiclesScreen extends StatefulWidget {
  const MyVehiclesScreen({super.key});

  @override
  State<MyVehiclesScreen> createState() => _MyVehiclesScreenState();
}

class _MyVehiclesScreenState extends State<MyVehiclesScreen> {
  final FirebaseFirestore _db = FirebaseFirestore.instance;
  final FirebaseAuth _auth = FirebaseAuth.instance;

  List<Map<String, dynamic>> _vehicles = [];
  bool _isLoading = true;

  String? _selectedVehicleForHistory;
  String _historyMonthFilter = 'All';
  String _historyYearFilter = 'All';
  String _historyServiceFilter = 'All';

  int _activeWashes = 0;
  int _monthlyServices = 0;

  @override
  void initState() {
    super.initState();
    _fetchVehicles();
  }

  Future<void> _fetchVehicles() async {
    final user = _auth.currentUser;
    if (user != null) {
      try {
        final snap = await _db.collection('vehicles').where('ownerId', isEqualTo: user.uid).get();
        if (mounted) {
          setState(() {
            _vehicles = snap.docs.map((e) {
              var data = e.data();
              data['id'] = e.id;
              return data;
            }).toList();
          });
          await _fetchStats(user.uid);
        }
      } catch (e) {
        print("Error fetching vehicles: $e");
      } finally {
        if (mounted) setState(() => _isLoading = false);
      }
    } else {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _fetchStats(String uid) async {
    try {
      final snap = await _db.collection('bookings').where('customerId', isEqualTo: uid).get();
      final now = DateTime.now();
      int active = 0;
      int monthly = 0;

      for (var doc in snap.docs) {
        final data = doc.data();
        final status = (data['status'] ?? '').toString().toLowerCase();
        
        if (status == 'pending' || status == 'queued' || status == 'in_progress') {
          active++;
        }

        final bDateRaw = data['bookingDate'];
        if (bDateRaw != null) {
          DateTime? d;
          if (bDateRaw is Timestamp) {
            d = bDateRaw.toDate();
          } else {
            d = DateTime.tryParse(bDateRaw.toString());
          }
          if (d != null && d.month == now.month && d.year == now.year) {
            monthly++;
          }
        }
      }

      if (mounted) {
        setState(() {
          _activeWashes = active;
          _monthlyServices = monthly;
        });
      }
    } catch (e) {
      print("Error fetching stats: $e");
    }
  }

  Future<void> _deleteVehicle(String id) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text("Delete Vehicle?"),
        content: const Text("Are you sure you want to remove this vehicle from your account?"),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text("CANCEL")),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red, foregroundColor: Colors.white),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text("DELETE"),
          ),
        ],
      ),
    );

    if (confirm == true) {
      setState(() => _isLoading = true);
      await _db.collection('vehicles').doc(id).delete();
      await _fetchVehicles();
    }
  }

  void _showVehicleHistoryDialog(String vehicleName) {
    setState(() {
      if (_selectedVehicleForHistory == vehicleName) {
        _selectedVehicleForHistory = null;
      } else {
        _selectedVehicleForHistory = vehicleName;
        _historyMonthFilter = 'All';
        _historyYearFilter = 'All';
        _historyServiceFilter = 'All';
      }
    });
  }

  void _showAddOrEditVehicleDialog({Map<String, dynamic>? existing}) {
    // Capture scaffold context before entering the dialog so SnackBars work.
    final scaffoldContext = context;

    String make = '';
    String model = '';

    if (existing != null) {
      final parts = (existing['vehicleName'] ?? '').split(' ');
      if (parts.isNotEmpty) {
        make = parts[0];
        if (parts.length > 1) {
          model = parts.sublist(1).join(' ');
        }
      }
    }

    final makeController  = TextEditingController(text: make);
    final modelController = TextEditingController(text: model);
    final plateController = TextEditingController(text: existing?['plateNumber'] ?? '');
    final colorController = TextEditingController(text: existing?['color'] ?? '');

    String selectedType = existing?['vehicleType'] ?? 'Sedan';
    if (!['Sedan', 'SUV', 'Truck', 'Van'].contains(selectedType)) {
      selectedType = 'Sedan';
    }

    String? photoUrl = existing?['photoUrl'];

    // Validates all fields and returns an error string, or null if valid.
    String? validateVehicleForm() {
      final makeText  = makeController.text.trim();
      final plateText = plateController.text.trim();
      final colorText = colorController.text.trim();

      if (makeText.isEmpty) return 'Vehicle make is required.';
      if (makeText.length > 30) return 'Vehicle make must be 30 characters or fewer.';

      if (plateText.isEmpty) return 'License plate is required.';
      if (plateText.length < 2 || plateText.length > 15) {
        return 'License plate must be between 2 and 15 characters.';
      }
      final plateRegex = RegExp(r'^[A-Za-z0-9\s\-]+$');
      if (!plateRegex.hasMatch(plateText)) {
        return 'License plate may only contain letters, numbers, spaces, and hyphens.';
      }

      if (colorText.isEmpty) return 'Vehicle color is required.';
      if (colorText.length > 30) return 'Color must be 30 characters or fewer.';

      return null;
    }

    showDialog(
      context: context,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            // Firestore document limit is 1 MB. Base64 adds ~33 % overhead,
            // so raw bytes must stay under ~700 KB to keep the encoded string
            // safely below 1 MB after the rest of the document is included.
            const int maxPhotoBytes = 700 * 1024;

            Future<void> pickImage() async {
              final picker = ImagePicker();
              final image = await picker.pickImage(
                source: ImageSource.gallery,
                imageQuality: 85,   // reduce size before encoding
              );
              if (image != null) {
                final bytes = await image.readAsBytes();
                if (bytes.length > maxPhotoBytes) {
                  if (scaffoldContext.mounted) {
                    ScaffoldMessenger.of(scaffoldContext).showSnackBar(
                      const SnackBar(
                        content: Text('Image must be smaller than 5 MB.'),
                        backgroundColor: Colors.red,
                      ),
                    );
                  }
                  return;
                }
                final b64 = base64Encode(bytes);
                setDialogState(() {
                  photoUrl = 'data:${image.mimeType ?? 'image/jpeg'};base64,$b64';
                });
              }
            }

            return AlertDialog(
              backgroundColor: Colors.white,
              title: Text(existing == null ? "Add New Vehicle" : "Edit Vehicle", style: const TextStyle(fontWeight: FontWeight.bold)),
              content: SingleChildScrollView(
                child: SizedBox(
                  width: 400,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Row(
                        children: [
                          Expanded(child: TextField(controller: makeController, decoration: const InputDecoration(labelText: "Make (e.g. Tesla)"))),
                          const SizedBox(width: 16),
                          Expanded(child: TextField(controller: modelController, decoration: const InputDecoration(labelText: "Model (e.g. Model S)"))),
                        ],
                      ),
                      const SizedBox(height: 16),
                      Row(
                        children: [
                          Expanded(child: TextField(controller: plateController, decoration: const InputDecoration(labelText: "License Plate"))),
                          const SizedBox(width: 16),
                          Expanded(
                            child: DropdownButtonFormField<String>(
                              value: selectedType,
                              decoration: const InputDecoration(labelText: "Size Type"),
                              items: ['Sedan', 'SUV', 'Truck', 'Van'].map((t) => DropdownMenuItem(value: t, child: Text(t))).toList(),
                              onChanged: (val) {
                                if (val != null) setDialogState(() => selectedType = val);
                              },
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      TextField(controller: colorController, decoration: const InputDecoration(labelText: "Color (e.g. White)")),
                      const SizedBox(height: 24),
                      Container(
                        width: double.infinity,
                        height: 120,
                        decoration: BoxDecoration(
                          color: const Color(0xFFF1F5F9),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: const Color(0xFFCBD5E1)),
                          image: photoUrl != null && _getVehicleImage(photoUrl) != null
                              ? DecorationImage(
                                  image: _getVehicleImage(photoUrl)!,
                                  fit: BoxFit.cover)
                              : null,
                        ),
                        child: photoUrl == null
                            ? InkWell(
                                onTap: pickImage,
                                child: const Column(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Icon(Icons.add_a_photo, color: Color(0xFF94A3B8), size: 32),
                                    SizedBox(height: 8),
                                    Text("Upload Vehicle Photo", style: TextStyle(color: Color(0xFF64748B))),
                                  ],
                                ),
                              )
                            : Align(
                                alignment: Alignment.topRight,
                                child: IconButton(
                                  icon: const Icon(Icons.close, color: Colors.white, shadows: [Shadow(blurRadius: 2, color: Colors.black)]),
                                  onPressed: () => setDialogState(() => photoUrl = null),
                                ),
                              ),
                      ),
                    ],
                  ),
                ),
              ),
              actions: [
                TextButton(onPressed: () => Navigator.pop(context), child: const Text("CANCEL")),
                ElevatedButton(
                  style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF0F172A), foregroundColor: Colors.white),
                  onPressed: () async {
                    final error = validateVehicleForm();
                    if (error != null) {
                      ScaffoldMessenger.of(scaffoldContext).showSnackBar(
                        SnackBar(content: Text(error), backgroundColor: Colors.red),
                      );
                      return;
                    }

                    final user = _auth.currentUser;
                    if (user == null) return;

                    final vName =
                        "${makeController.text.trim()} ${modelController.text.trim()}"
                            .trim();

                    final Map<String, dynamic> data = {
                      'ownerId': user.uid,
                      'vehicleName': vName,
                      'plateNumber': plateController.text.trim().toUpperCase(),
                      'color': colorController.text.trim(),
                      'vehicleType': selectedType,
                      if (photoUrl != null) 'photoUrl': photoUrl!,
                    };

                    if (existing == null) {
                      data['createdAt'] = FieldValue.serverTimestamp();
                      await _db.collection('vehicles').add(data);
                    } else {
                      await _db.collection('vehicles').doc(existing['id']).update(data);
                    }

                    if (context.mounted) Navigator.pop(context);
                    if (mounted) _fetchVehicles();
                  },
                  child: Text(existing == null ? "ADD VEHICLE" : "SAVE CHANGES"),
                )
              ],
            );
          },
        );
      },
    );
  }

  ImageProvider? _getVehicleImage(String? urlOrBase64) {
    if (urlOrBase64 == null || urlOrBase64.isEmpty) return null;
    
    if (urlOrBase64.startsWith('data:')) {
      try {
        final base64Part = urlOrBase64.split(',').last;
        return MemoryImage(base64Decode(base64Part));
      } catch (e) {
        debugPrint("Error decoding base64 vehicle image: $e");
        return null;
      }
    }
    
    if (!urlOrBase64.startsWith('http://') && !urlOrBase64.startsWith('https://')) {
      try {
        final cleaned = urlOrBase64.replaceAll(RegExp(r'\s+'), '');
        return MemoryImage(base64Decode(cleaned));
      } catch (_) {}
    }
    
    return NetworkImage(urlOrBase64);
  }

  @override
  Widget build(BuildContext context) {
    return DashboardLayout(
      currentRoute: '/vehicles',
      child: Scaffold(
        backgroundColor: const Color(0xFFF8FAFC),
        body: _isLoading
            ? const Center(child: CircularProgressIndicator())
            : SingleChildScrollView(
                padding: const EdgeInsets.all(16.0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text("My Vehicles", style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold, color: Color(0xFF0F172A))),
                    const SizedBox(height: 8),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Expanded(
                          child: Text(
                            "Manage and monitor your enterprise vehicle lineup",
                            style: TextStyle(fontSize: 14, color: Color(0xFF64748B)),
                          ),
                        ),
                        const SizedBox(width: 16),
                        ElevatedButton.icon(
                          onPressed: () => _showAddOrEditVehicleDialog(),
                          icon: const Icon(Icons.add, size: 18),
                          label: const Text("Add Vehicle"),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFF0E7490),
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 32),
                    _buildStatsRow(context),
                    const SizedBox(height: 32),
                    Wrap(
                      spacing: 24,
                      runSpacing: 24,
                      alignment: WrapAlignment.center,
                      children: [
                        ..._vehicles.map((v) => Container(
                              constraints: const BoxConstraints(maxWidth: 350),
                              width: MediaQuery.of(context).size.width > 380 ? 350 : double.infinity,
                              child: _buildVehicleCard(v),
                            )),
                      ],
                    ),
                    if (_selectedVehicleForHistory != null) ...[
                      const SizedBox(height: 48),
                      _buildHistoryTable(),
                    ],
                  ],
                ),
              ),
      ),
    );
  }

  Widget _buildStatsRow(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final double width = constraints.maxWidth;
        
        double card1And2Width;
        double card3Width;
        
        if (width < 340) {
          // Ultra-narrow mobile: all 3 stacked vertically
          card1And2Width = width;
          card3Width = width;
        } else if (width < 1000) {
          // Mobile & Tablet: 2 cards in first row, 3rd card full-width in second row
          card1And2Width = (width - 16) / 2;
          card3Width = width;
        } else {
          // Desktop: all 3 in one row
          card1And2Width = (width - 32) / 3;
          card3Width = card1And2Width;
        }
        
        return Wrap(
          spacing: 16,
          runSpacing: 16,
          children: [
            SizedBox(width: card1And2Width, child: _buildStatCard("Total Vehicles", _vehicles.length.toString(), "In Garage")),
            SizedBox(width: card1And2Width, child: _buildStatCard("Active Washes", _activeWashes.toString(), "In Progress", isNegative: _activeWashes == 0)),
            SizedBox(width: card3Width, child: _buildStatCard("Monthly Services", _monthlyServices.toString(), "This Month")),
          ],
        );
      },
    );
  }

  Widget _buildStatCard(String title, String value, String change, {bool isNegative = false}) {
    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Text(
                  title, 
                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Color(0xFF64748B)),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(width: 8),
              Flexible(
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  decoration: BoxDecoration(
                    color: isNegative ? const Color(0xFFFEF2F2) : const Color(0xFFF0FDF4),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    change,
                    style: TextStyle(
                      fontSize: 8,
                      fontWeight: FontWeight.bold,
                      color: isNegative ? const Color(0xFFDC2626) : const Color(0xFF16A34A),
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              )
            ],
          ),
          const SizedBox(height: 16),
          Text(
            value,
            style: const TextStyle(fontSize: 32, fontWeight: FontWeight.bold, color: Color(0xFF0F172A)),
          ),
          const SizedBox(height: 16),
          Container(
            height: 4,
            width: double.infinity,
            decoration: BoxDecoration(color: const Color(0xFFE2E8F0), borderRadius: BorderRadius.circular(2)),
            child: FractionallySizedBox(
              alignment: Alignment.centerLeft,
              widthFactor: 0.7,
              child: Container(
                decoration: BoxDecoration(color: const Color(0xFF0E7490), borderRadius: BorderRadius.circular(2)),
              ),
            ),
          )
        ],
      ),
    );
  }

  Widget _buildVehicleCard(Map<String, dynamic> v) {
    final photoUrl = v['photoUrl'];
    
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            height: 180,
            decoration: BoxDecoration(
              borderRadius: const BorderRadius.vertical(top: Radius.circular(11)),
              color: const Color(0xFF1E293B),
              image: photoUrl != null && _getVehicleImage(photoUrl) != null
                  ? DecorationImage(
                      image: _getVehicleImage(photoUrl)!,
                      fit: BoxFit.cover)
                  : null,
            ),
            child: Stack(
              children: [
                if (photoUrl == null)
                  const Center(child: Icon(Icons.directions_car, size: 64, color: Colors.white24)),
                Positioned(
                  top: 16,
                  right: 16,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    decoration: BoxDecoration(
                      color: Colors.white.withOpacity(0.9),
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        CircleAvatar(radius: 3, backgroundColor: Color(0xFF10B981)),
                        SizedBox(width: 6),
                        Text(
                          "READY",
                          style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Color(0xFF0F172A)),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(24.0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(
                      child: Text(
                        v['vehicleName'] ?? 'Unknown Vehicle',
                        style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: Color(0xFF0F172A)),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                      decoration: BoxDecoration(color: const Color(0xFFE2E8F0), borderRadius: BorderRadius.circular(4)),
                      child: Text(
                        v['plateNumber'] ?? 'NO-PLATE',
                        style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Color(0xFF475569)),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  "${v['color'] ?? 'Unknown color'} • ${v['vehicleType'] ?? 'Vehicle'}",
                  style: const TextStyle(fontSize: 13, color: Color(0xFF64748B)),
                ),
                const SizedBox(height: 24),
                StreamBuilder<QuerySnapshot>(
                  stream: _db.collection('bookings')
                      .where('customerId', isEqualTo: _auth.currentUser?.uid)
                      .where('vehicleName', isEqualTo: v['vehicleName'])
                      .snapshots(),
                  builder: (context, snapshot) {
                    String status = "NO BOOKING";
                    Color statusColor = const Color(0xFF64748B);
                    Color barColor = const Color(0xFFE2E8F0);

                    if (snapshot.hasData && snapshot.data!.docs.isNotEmpty) {
                      var docs = snapshot.data!.docs;
                      // Sort locally to avoid Firebase index requirement
                      docs.sort((a, b) {
                        final dateA = (a.data() as Map<String, dynamic>)['bookingDate']?.toString() ?? '';
                        final dateB = (b.data() as Map<String, dynamic>)['bookingDate']?.toString() ?? '';
                        return dateB.compareTo(dateA); // Descending
                      });

                      final latestBooking = docs.first.data() as Map<String, dynamic>;
                      final rawStatus = (latestBooking['status'] ?? 'pending').toString().toLowerCase();
                      
                      if (rawStatus == 'pending' || rawStatus == 'queued') {
                        status = "QUEUED";
                        statusColor = const Color(0xFFD97706);
                        barColor = const Color(0xFFFCD34D);
                      } else if (rawStatus == 'in_progress') {
                        status = "IN PROGRESS";
                        statusColor = const Color(0xFF0284C7);
                        barColor = const Color(0xFF38BDF8);
                      } else if (rawStatus == 'completed') {
                        status = "COMPLETED";
                        statusColor = const Color(0xFF16A34A);
                        barColor = const Color(0xFF4ADE80);
                      } else {
                        status = rawStatus.toUpperCase();
                        statusColor = const Color(0xFF0F172A);
                      }
                    }

                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            const Text("WASH PROGRESS", style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Color(0xFF64748B))),
                            Text(status, style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: statusColor)),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Container(
                          height: 4,
                          width: double.infinity,
                          decoration: BoxDecoration(color: barColor, borderRadius: BorderRadius.circular(2)),
                        ),
                      ],
                    );
                  },
                ),
                const SizedBox(height: 24),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    TextButton(
                      onPressed: () => _showVehicleHistoryDialog(v['vehicleName'] ?? 'Unknown'),
                      style: TextButton.styleFrom(
                        padding: EdgeInsets.zero,
                        foregroundColor: const Color(0xFF0E7490),
                      ),
                      child: const Row(
                        children: [
                          Text("View History", style: TextStyle(fontWeight: FontWeight.bold)),
                          SizedBox(width: 4),
                          Icon(Icons.chevron_right, size: 16),
                        ],
                      ),
                    ),
                    PopupMenuButton<String>(
                      icon: const Icon(Icons.more_vert, color: Color(0xFF64748B)),
                      onSelected: (val) {
                        if (val == 'edit') {
                          _showAddOrEditVehicleDialog(existing: v);
                        } else if (val == 'delete') {
                          _deleteVehicle(v['id']);
                        }
                      },
                      itemBuilder: (context) => [
                        const PopupMenuItem(value: 'edit', child: Text("Edit Vehicle")),
                        const PopupMenuItem(value: 'delete', child: Text("Delete Vehicle", style: TextStyle(color: Colors.red))),
                      ],
                    ),
                  ],
                )
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildAddVehicleCard() {
    return InkWell(
      onTap: () => _showAddOrEditVehicleDialog(),
      child: Container(
        height: 380,
        decoration: BoxDecoration(
          color: const Color(0xFFF8FAFC),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: const Color(0xFFCBD5E1), style: BorderStyle.solid), // Dashed normally but solid is fine
        ),
        child: Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                padding: const EdgeInsets.all(12),
                decoration: const BoxDecoration(color: Color(0xFFE2E8F0), shape: BoxShape.circle),
                child: const Icon(Icons.add, color: Color(0xFF0F172A), size: 24),
              ),
              const SizedBox(height: 16),
              const Text("Expand Your Fleet", style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Color(0xFF0F172A))),
              const SizedBox(height: 8),
              const Text("Register a new vehicle for washing\nservices", textAlign: TextAlign.center, style: TextStyle(fontSize: 12, color: Color(0xFF64748B))),
            ],
          ),
        ),
      ),
    );
  }
  Widget _buildHistoryTable() {
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFE2E8F0)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.02),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.all(24.0),
            child: Wrap(
              spacing: 16,
              runSpacing: 16,
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      "History: $_selectedVehicleForHistory",
                      style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Color(0xFF0F172A)),
                    ),
                    const SizedBox(height: 4),
                    const Text("Review past wash sessions and expenses.", style: TextStyle(fontSize: 13, color: Color(0xFF64748B))),
                  ],
                ),
                Wrap(
                  spacing: 12,
                  runSpacing: 12,
                  children: [
                    _buildFilterDropdown('Month', _historyMonthFilter, ['All', '01', '02', '03', '04', '05', '06', '07', '08', '09', '10', '11', '12'], (v) => setState(() => _historyMonthFilter = v!)),
                    _buildFilterDropdown('Year', _historyYearFilter, ['All', '2023', '2024', '2025', '2026'], (v) => setState(() => _historyYearFilter = v!)),
                  ],
                )
              ],
            ),
          ),
          const Divider(height: 1, color: Color(0xFFE2E8F0)),
          Container(
            color: const Color(0xFFF8FAFC),
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 12),
            child: const Row(
              children: [
                Expanded(flex: 2, child: Text("BOOK ID", style: TextStyle(fontSize: 9, fontWeight: FontWeight.bold, color: Color(0xFF64748B)))),
                Expanded(flex: 2, child: Text("DATE", style: TextStyle(fontSize: 9, fontWeight: FontWeight.bold, color: Color(0xFF64748B)))),
                Expanded(flex: 2, child: Text("SERVICE", style: TextStyle(fontSize: 9, fontWeight: FontWeight.bold, color: Color(0xFF64748B)))),
                Expanded(flex: 2, child: Text("STATUS", style: TextStyle(fontSize: 9, fontWeight: FontWeight.bold, color: Color(0xFF64748B)))),
                Expanded(flex: 2, child: Align(alignment: Alignment.centerRight, child: Text("AMOUNT", style: TextStyle(fontSize: 9, fontWeight: FontWeight.bold, color: Color(0xFF64748B))))),
              ],
            ),
          ),
          const Divider(height: 1, color: Color(0xFFE2E8F0)),
          StreamBuilder<QuerySnapshot>(
            stream: _db.collection('bookings')
                .where('customerId', isEqualTo: _auth.currentUser?.uid)
                .where('vehicleName', isEqualTo: _selectedVehicleForHistory)
                .snapshots(),
            builder: (context, snapshot) {
              if (snapshot.connectionState == ConnectionState.waiting) {
                return const Padding(padding: EdgeInsets.all(32), child: Center(child: CircularProgressIndicator()));
              }
              if (!snapshot.hasData || snapshot.data!.docs.isEmpty) {
                return const Padding(padding: EdgeInsets.all(16), child: Center(child: Text("No history found for this vehicle.", style: TextStyle(color: Color(0xFF64748B)))));
              }

              var docs = snapshot.data!.docs.toList();
              // Sort locally to avoid Firebase index requirement
              docs.sort((a, b) {
                final dateA = (a.data() as Map<String, dynamic>)['bookingDate']?.toString() ?? '';
                final dateB = (b.data() as Map<String, dynamic>)['bookingDate']?.toString() ?? '';
                return dateB.compareTo(dateA); // Descending
              });

              // Apply filters locally since Firestore composite indexes would be complex here
              if (_historyMonthFilter != 'All') {
                docs = docs.where((d) {
                  final date = (d.data() as Map<String, dynamic>)['bookingDate']?.toString() ?? '';
                  if (date.length >= 7) {
                    return date.substring(5, 7) == _historyMonthFilter;
                  }
                  return false;
                }).toList();
              }
              if (_historyYearFilter != 'All') {
                docs = docs.where((d) {
                  final date = (d.data() as Map<String, dynamic>)['bookingDate']?.toString() ?? '';
                  if (date.length >= 4) {
                    return date.substring(0, 4) == _historyYearFilter;
                  }
                  return false;
                }).toList();
              }

              if (docs.isEmpty) {
                return const Padding(padding: EdgeInsets.all(16), child: Center(child: Text("No records match your filters.", style: TextStyle(color: Color(0xFF64748B)))));
              }

              return Column(
                children: docs.map((doc) {
                  final data = doc.data() as Map<String, dynamic>;
                  final rawDate = data['bookingDate']?.toString() ?? '';
                  final displayDate = rawDate.length > 10 ? rawDate.substring(0, 10) : rawDate;
                  final service = data['serviceName'] ?? 'Unknown Service';
                  final amount = data['totalAmount'] ?? 0;
                  final status = (data['status'] ?? 'pending').toString().toUpperCase();

                  final bookingId = doc.id.substring(0, 6).toUpperCase();

                  Color statusColor = const Color(0xFF16A34A);
                  Color statusBg = const Color(0xFFDCFCE7);
                  if (status == 'PENDING' || status == 'QUEUED') {
                    statusColor = const Color(0xFFD97706);
                    statusBg = const Color(0xFFFEF3C7);
                  } else if (status == 'IN_PROGRESS') {
                    statusColor = const Color(0xFF0284C7);
                    statusBg = const Color(0xFFE0F2FE);
                  }

                  return Column(
                    children: [
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 16),
                        child: Row(
                          children: [
                            Expanded(flex: 2, child: Text(bookingId, style: const TextStyle(fontSize: 10, color: Color(0xFF475569), fontWeight: FontWeight.bold))),
                            Expanded(flex: 2, child: Text(displayDate, style: const TextStyle(fontSize: 10, color: Color(0xFF475569)))),
                            Expanded(flex: 2, child: Text(service, style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w600, color: Color(0xFF0F172A)))),
                            Expanded(
                              flex: 2, 
                              child: Align(
                                alignment: Alignment.centerLeft,
                                child: Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
                                  decoration: BoxDecoration(color: statusBg, borderRadius: BorderRadius.circular(12)),
                                  child: Text(status.replaceAll('_', ' '), style: TextStyle(fontSize: 8, fontWeight: FontWeight.bold, color: statusColor), maxLines: 1, overflow: TextOverflow.ellipsis),
                                ),
                              ),
                            ),
                            Expanded(flex: 2, child: Align(alignment: Alignment.centerRight, child: Text("\$${amount.toStringAsFixed(2)}", style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w600, color: Color(0xFF0F172A))))),
                          ],
                        ),
                      ),
                      const Divider(height: 1, color: Color(0xFFF1F5F9)),
                    ],
                  );
                }).toList(),
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _buildFilterDropdown(String label, String value, List<String> items, void Function(String?) onChanged) {
    return Container(
      height: 36,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(
        color: const Color(0xFFF8FAFC),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text("$label: ", style: const TextStyle(fontSize: 12, color: Color(0xFF64748B))),
          DropdownButton<String>(
            value: value,
            underline: const SizedBox(),
            icon: const Icon(Icons.keyboard_arrow_down, size: 16, color: Color(0xFF475569)),
            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Color(0xFF0F172A)),
            items: items.map((i) => DropdownMenuItem(value: i, child: Text(i))).toList(),
            onChanged: onChanged,
          ),
        ],
      ),
    );
  }
}
