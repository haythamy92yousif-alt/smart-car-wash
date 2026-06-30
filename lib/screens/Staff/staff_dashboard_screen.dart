import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:image_picker/image_picker.dart';
import 'package:firebase_core/firebase_core.dart';
import '../auth/login_screen.dart';
import '../../services/audit_log_service.dart';

class StaffDashboardScreen extends StatefulWidget {
  const StaffDashboardScreen({super.key});

  @override
  State<StaffDashboardScreen> createState() => _StaffDashboardScreenState();
}

class _StaffDashboardScreenState extends State<StaffDashboardScreen> {
  final FirebaseFirestore _db = FirebaseFirestore.instance;
  final FirebaseAuth _auth = FirebaseAuth.instance;
  final FirebaseStorage _storage = FirebaseStorage.instance;

  String? _centerId;
  String? _staffName = "Staff Member";
  String? _staffEmail = "";
  String? _staffPhone = "";
  String? _profileImageUrl;
  String _platformName = "CarWash";
  String? _logoUrl;
  bool _isLoading = true;

  String _currentView = "Dashboard";

  // New Walk-in form state
  final _bookingFormKey = GlobalKey<FormState>();
  final _nameCtrl = TextEditingController();
  final _emailCtrl = TextEditingController();
  final _phoneCtrl = TextEditingController();
  final _vehicleNameCtrl = TextEditingController();
  final _vehicleColorCtrl = TextEditingController();
  Map<String, dynamic>? _selectedService;
  String _paymentMethod = 'Cash';
  String _selectedTimeSlot = "Now (Instant)";
  final List<String> _todayTimeSlots = [
    "Now (Instant)",
    "09:00 AM", "10:00 AM", "11:00 AM", "12:00 PM", 
    "01:00 PM", "02:00 PM", "03:00 PM", "04:00 PM", "05:00 PM", "06:00 PM"
  ];
  List<Map<String, dynamic>> _availableServices = [];
  String _customerSearchQuery = '';
  String? _selectedCustomerId;

  @override
  void initState() {
    super.initState();
    _guardAccess();
  }

  Future<void> _guardAccess() async {
    final user = _auth.currentUser;
    if (user == null) {
      _redirectToLogin('Please log in to continue.');
      return;
    }
    final doc = await _db.collection('users').doc(user.uid).get();
    final role   = doc.data()?['role']   as String?;
    final status = doc.data()?['status'] as String?;
    if (role != 'staff') {
      await _auth.signOut();
      _redirectToLogin('Access denied. Staff credentials required.');
      return;
    }
    if (status != 'active') {
      await _auth.signOut();
      _redirectToLogin('Your account has been deactivated. Contact support.');
      return;
    }
    _fetchStaffData();
  }

  void _redirectToLogin(String message) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      Navigator.pushAndRemoveUntil(
        context,
        MaterialPageRoute(builder: (_) => const LoginScreen()),
        (route) => false,
      );
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(message),
          backgroundColor: Colors.red,
          duration: const Duration(seconds: 4),
        ),
      );
    });
  }

  Future<void> _fetchStaffData() async {
    final user = _auth.currentUser;
    if (user != null) {
      final doc = await _db.collection('users').doc(user.uid).get();
      if (doc.exists && mounted) {
        final data = doc.data()!;
        setState(() {
          _centerId = data['centerId'];
          _staffName = data['name'] ?? "Staff Member";
          _staffEmail = data['email'] ?? user.email;
          _staffPhone = data['phone'] ?? "";
          _profileImageUrl = data['profileImageUrl'];
        });
        if (_centerId != null) {
          final centerDoc = await _db.collection('car_wash_centers').doc(_centerId).get();
          if (centerDoc.exists && mounted) {
            setState(() {
              _platformName = centerDoc.data()?['platformDisplayName'] ?? "CarWash";
              _logoUrl = centerDoc.data()?['logoUrl'];
            });
          }
        }
        if (mounted) setState(() => _isLoading = false);
        _fetchServices();
      }
    } else {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _fetchServices() async {
    if (_centerId == null) return;
    try {
      // Querying by centerId satisfies security rules without needing a composite index
      final query = await _db.collection('services').where('centerId', isEqualTo: _centerId).get();
      if (mounted) {
        setState(() {
          _availableServices = query.docs
              .map((d) => {'id': d.id, ...d.data()})
              .where((s) => s['availabilityStatus'] == 'available')
              .toList();
          if (_availableServices.isNotEmpty) {
            _selectedService = _availableServices.first;
          }
        });
      }
    } catch (e) {
      print("Error fetching services: $e");
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text("Firebase Rule Error: $e"), backgroundColor: Colors.red));
      }
    }
  }

  Future<void> _updateStaffProfile() async {
    final user = _auth.currentUser;
    if (user != null) {
      try {
        await _db.collection('users').doc(user.uid).update({
          'phone': _staffPhone,
          'email': _staffEmail,
          if (_profileImageUrl != null) 'profileImageUrl': _profileImageUrl,
        });
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Profile updated successfully")));
        }
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text("Error updating: $e")));
        }
      }
    }
  }

  Future<void> _pickAndUploadImage() async {
    final ImagePicker picker = ImagePicker();
    final XFile? image = await picker.pickImage(source: ImageSource.gallery);
    
    if (image != null) {
      final user = _auth.currentUser;
      if (user == null) return;
      
      try {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Processing image... Please wait.")));
        }
        
        final Uint8List data = await image.readAsBytes();
        
        // Convert to Base64 to bypass Firebase Storage CORS restrictions on Web
        final base64String = base64Encode(data);
        final mimeType = image.mimeType ?? 'image/jpeg';
        final dataUri = 'data:$mimeType;base64,$base64String';
        
        if (mounted) {
          setState(() {
            _profileImageUrl = dataUri;
          });
          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Image processed! Saving profile..."), backgroundColor: Colors.green));
        }
        
        await _updateStaffProfile();
      } catch (e) {
        print("Upload Error: $e");
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text("Error processing image: $e"), backgroundColor: Colors.red));
        }
      }
    }
  }

  Future<void> _submitNewWalkin() async {
    if (_centerId == null || _selectedService == null) return;
    if (!_bookingFormKey.currentState!.validate()) return;

    try {
      final price = (_selectedService!['price'] as num).toDouble();
      
      String? customerUserId = _selectedCustomerId;
      String emailText = _emailCtrl.text.trim();
      String phoneText = _phoneCtrl.text.trim();
      String nameText = _nameCtrl.text.trim();
      
      // If email is provided and it's a NEW walk-in, create the user account
      if (customerUserId == null && emailText.isNotEmpty && emailText.contains('@')) {
        FirebaseApp tempApp = await Firebase.initializeApp(name: 'SecondaryApp', options: Firebase.app().options);
        try {
          final tempAuth = FirebaseAuth.instanceFor(app: tempApp);
          final tempDb = FirebaseFirestore.instanceFor(app: tempApp);
          
          UserCredential uc = await tempAuth.createUserWithEmailAndPassword(email: emailText, password: "TempPassword123!");
          customerUserId = uc.user!.uid;
          
          // Write using temp app (authenticated as new customer) to satisfy 'isOwnUser' security rules
          await tempDb.collection('users').doc(customerUserId).set({
            'centerId': _centerId,
            'role': 'customer',
            'fullName': nameText,
            'email': emailText,
            'phoneNumber': phoneText,
            'status': 'active',
            'createdAt': DateTime.now().toIso8601String(),
          });
          
          await tempDb.collection('vehicles').add({
            'ownerId': customerUserId,
            'plateNumber': _vehicleNameCtrl.text,
            'make': 'Walk-in',
            'model': 'Walk-in',
            'color': _vehicleColorCtrl.text,
          });

          await tempAuth.sendPasswordResetEmail(email: emailText);
          if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Account activation email sent to customer.")));
        } on FirebaseAuthException catch (e) {
          if (e.code == 'email-already-in-use') {
            if (mounted) {
              ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                content: Text("Email is already registered! Please search for them in the 'Customers' tab to book."),
                backgroundColor: Colors.red,
                duration: Duration(seconds: 5),
              ));
            }
            await tempApp.delete();
            return; // Abort booking
          }
          print("FirebaseAuth error: $e");
        } catch (e) {
          print("Error creating user: $e");
        } finally {
          await tempApp.delete();
        }
      }

      final bookingStatus = _selectedTimeSlot == "Now (Instant)" ? 'queued' : 'pending';
      final isWalkIn = true; // Always true for bookings created by Staff at the center (satisfies Firebase rules)

      // Create booking
      final bookingRef = await _db.collection('bookings').add({
        'centerId': _centerId,
        if (customerUserId != null) 'customerId': customerUserId,
        'customerName': nameText,
        'customerEmail': emailText,
        'customerPhone': phoneText,
        'vehicleName': _vehicleNameCtrl.text,
        'vehicleColor': _vehicleColorCtrl.text,
        'serviceId': _selectedService!['id'],
        'serviceName': _selectedService!['serviceName'],
        'totalAmount': price,
        'status': bookingStatus,
        'isWalkIn': isWalkIn,
        'timeSlot': _selectedTimeSlot,
        'paymentMethod': _paymentMethod,
        'bookingDate': DateTime.now().toIso8601String(),
      });

      // Create transaction
      await _db.collection('transactions').add({
        'centerId': _centerId,
        'bookingId': bookingRef.id,
        'amount': price,
        'paymentMethod': _paymentMethod.toLowerCase().replaceAll(' ', '_'),
        'paymentStatus': 'completed',
        'transactionDate': DateTime.now().toIso8601String(),
        'customerName': nameText,
        'customerEmail': emailText,
      });

      await AuditLogService.log(
        action: 'booking.create_walkin',
        targetType: 'booking',
        targetId: bookingRef.id,
        centerId: _centerId,
        details: {
          'customerName': nameText,
          'amount': price,
          'paymentMethod': _paymentMethod,
        },
      );

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Booking & Payment Successful!"), backgroundColor: Colors.green));
        // Reset form
        _bookingFormKey.currentState!.reset();
        setState(() {
          _nameCtrl.clear();
          _emailCtrl.clear();
          _phoneCtrl.clear();
          _vehicleNameCtrl.clear();
          _vehicleColorCtrl.clear();
          _selectedTimeSlot = "Now (Instant)";
          _paymentMethod = 'Cash';
          _selectedCustomerId = null;
          _currentView = "Dashboard";
        });
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text("Error: $e")));
      }
    }
  }

  void _updateBookingStatus(String bookingId, String currentStatus) async {
    String nextStatus = 'queued';
    if (currentStatus == 'queued' || currentStatus == 'pending') nextStatus = 'in_progress';
    else if (currentStatus == 'in_progress') nextStatus = 'completed';
    else return;

    await _db.collection('bookings').doc(bookingId).update({'status': nextStatus});

    await AuditLogService.log(
      action: nextStatus == 'completed' ? 'booking.complete' : 'booking.start',
      targetType: 'booking',
      targetId: bookingId,
      centerId: _centerId,
      details: {'fromStatus': currentStatus, 'toStatus': nextStatus},
    );
  }

  String _getCustomerDisplay(Map<String, dynamic> data) {
    String name = data['customerName']?.toString() ?? '';
    if (name.isEmpty || name.toLowerCase() == 'customer' || name.toLowerCase() == 'unknown name') {
      name = data['customerEmail']?.toString() ?? '';
    }
    if (name.isEmpty) {
      name = data['customerPhone']?.toString() ?? '';
    }
    if (name.isEmpty) {
      name = 'Walk-in Customer';
    }
    return name;
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    if (_currentView == "ScreenCasting") {
      return _buildScreenCastingFullscreen();
    }

    return Scaffold(
      backgroundColor: const Color(0xFFF1F5F9),
      body: Row(
        children: [
          _buildLeftSidebar(),
          Expanded(
            child: Column(
              children: [
                _buildTopBar(),
                Expanded(
                  child: _buildMainContent(),
                ),
                _buildBottomStatusBar(),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMainContent() {
    switch (_currentView) {
      case "Dashboard":
        return _buildDashboardView();
      case "NewBooking":
        return _buildNewWalkinView();
      case "Customers":
        return _buildCustomersView();
      case "Settings":
        return _buildSettingsView();
      default:
        return _buildDashboardView();
    }
  }

  Widget _buildLeftSidebar() {
    return Container(
      width: 200,
      decoration: const BoxDecoration(color: Color(0xFFF8FAFC), border: Border(right: BorderSide(color: Color(0xFFE2E8F0)))),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 24, 16, 28),
            child: Row(
              children: [
                if (_logoUrl != null && _logoUrl!.isNotEmpty)
                  CircleAvatar(radius: 12, backgroundImage: NetworkImage(_logoUrl!), backgroundColor: Colors.transparent)
                else
                  const Icon(Icons.waves, color: Color(0xFF38BDF8), size: 24),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    _platformName,
                    style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: Color(0xFF0F172A)),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
          ),
          _buildSidebarItem(icon: Icons.dashboard_outlined, label: "Dashboard", view: "Dashboard"),
          _buildSidebarItem(icon: Icons.add_circle_outline, label: "New Booking", view: "NewBooking"),
          _buildSidebarItem(icon: Icons.people_outline, label: "Customers", view: "Customers"),
          _buildSidebarItem(icon: Icons.tv_outlined, label: "Screen Casting", view: "ScreenCasting"),
          _buildSidebarItem(icon: Icons.settings_outlined, label: "Settings", view: "Settings"),
          const Spacer(),
          const Divider(height: 1, color: Color(0xFFE2E8F0)),
          const SizedBox(height: 8),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12.0, vertical: 3.0),
            child: InkWell(
              onTap: () async {
                await _auth.signOut();
                if (mounted) {
                  Navigator.pushAndRemoveUntil(
                    context,
                    MaterialPageRoute(builder: (_) => const LoginScreen()),
                    (route) => false,
                  );
                }
              },
              borderRadius: BorderRadius.circular(6),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                child: const Row(
                  children: [
                    Icon(Icons.logout, size: 18, color: Color(0xFF475569)),
                    SizedBox(width: 10),
                    Text("Sign Out", style: TextStyle(fontSize: 12, fontWeight: FontWeight.w500, color: Color(0xFF475569))),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 16),
        ],
      ),
    );
  }

  Widget _buildSidebarItem({required IconData icon, required String label, required String view}) {
    final active = _currentView == view;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12.0, vertical: 3.0),
      child: InkWell(
        onTap: () {
          if (view == 'NewBooking' && _currentView != 'NewBooking') {
            _selectedCustomerId = null;
            _nameCtrl.clear();
            _emailCtrl.clear();
            _phoneCtrl.clear();
            _vehicleNameCtrl.clear();
            _vehicleColorCtrl.clear();
          }
          setState(() => _currentView = view);
        },
        borderRadius: BorderRadius.circular(6),
        child: Container(
          decoration: BoxDecoration(color: active ? const Color(0xFF38BDF8) : Colors.transparent, borderRadius: BorderRadius.circular(6)),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          child: Row(
            children: [
              Icon(icon, size: 18, color: active ? Colors.white : const Color(0xFF475569)),
              const SizedBox(width: 10),
              Text(
                label,
                style: TextStyle(fontSize: 12, fontWeight: active ? FontWeight.w600 : FontWeight.w500, color: active ? Colors.white : const Color(0xFF475569)),
              ),
            ],
          ),
        ),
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
              decoration: BoxDecoration(color: const Color(0xFFF1F5F9), borderRadius: BorderRadius.circular(6), border: Border.all(color: const Color(0xFFE2E8F0))),
              child: const Row(
                children: [
                  SizedBox(width: 12),
                  Icon(Icons.search, size: 16, color: Color(0xFF94A3B8)),
                  SizedBox(width: 8),
                  Text("Search customer or license plate...", style: TextStyle(color: Color(0xFF94A3B8), fontSize: 13)),
                ],
              ),
            ),
          ),
          const SizedBox(width: 24),
          IconButton(icon: const Icon(Icons.notifications_none, color: Color(0xFF0F172A), size: 20), onPressed: () {}),
          const SizedBox(width: 12),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(color: const Color(0xFFF1F5F9), borderRadius: BorderRadius.circular(20)),
            child: Row(
              children: [
                CircleAvatar(
                  radius: 12,
                  backgroundColor: const Color(0xFF334155),
                  backgroundImage: _profileImageUrl != null && _profileImageUrl!.isNotEmpty ? NetworkImage(_profileImageUrl!) : null,
                  child: _profileImageUrl == null || _profileImageUrl!.isEmpty ? const Icon(Icons.person, color: Colors.white, size: 14) : null,
                ),
                const SizedBox(width: 8),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(_staffName ?? "Staff Member", style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Color(0xFF0F172A))),
                    const Text("STAFF", style: TextStyle(fontSize: 8, color: Color(0xFF64748B), fontWeight: FontWeight.w600)),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDashboardView() {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text("STAFF Dashboard", style: TextStyle(fontSize: 26, fontWeight: FontWeight.bold, color: Color(0xFF0F172A))),
          const SizedBox(height: 6),
          const Text("Live Queue Management and Booking Operations.", style: TextStyle(fontSize: 13, color: Color(0xFF64748B))),
          const SizedBox(height: 24),
          _buildLiveQueueSection(),
        ],
      ),
    );
  }

  Widget _buildLiveQueueSection() {
    if (_centerId == null) return const Text("Center ID not found.");

    return Container(
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(8), border: Border.all(color: const Color(0xFFE2E8F0))),
      child: Column(
        children: [
          const Padding(
            padding: EdgeInsets.all(16),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text("Upcoming Queue", style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: Color(0xFF0F172A))),
              ],
            ),
          ),
          const Divider(height: 1, color: Color(0xFFE2E8F0)),
          Container(
            color: const Color(0xFFF8FAFC),
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
            child: const Row(
              children: [
                Expanded(flex: 2, child: Text("CUSTOMER", style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Color(0xFF64748B)))),
                Expanded(flex: 2, child: Text("VEHICLE", style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Color(0xFF64748B)))),
                Expanded(flex: 2, child: Text("SERVICE", style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Color(0xFF64748B)))),
                Expanded(flex: 2, child: Text("STATUS", style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Color(0xFF64748B)))),
                Expanded(flex: 2, child: Align(alignment: Alignment.centerRight, child: Text("ACTIONS", style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Color(0xFF64748B))))),
              ],
            ),
          ),
          StreamBuilder<QuerySnapshot>(
            stream: _db.collection('bookings').where('centerId', isEqualTo: _centerId).where('status', whereIn: ['pending', 'queued', 'in_progress']).snapshots(),
            builder: (context, snapshot) {
              if (snapshot.connectionState == ConnectionState.waiting) return const Padding(padding: EdgeInsets.all(20), child: CircularProgressIndicator());
              if (snapshot.hasError) return const Padding(padding: EdgeInsets.all(20), child: Text("Error fetching queue"));
              
              var docs = snapshot.data?.docs ?? [];
              if (docs.isEmpty) return const Padding(padding: EdgeInsets.all(20), child: Text("No upcoming vehicles."));

              docs.sort((a, b) {
                final dateA = (a.data() as Map)['bookingDate'] ?? '';
                final dateB = (b.data() as Map)['bookingDate'] ?? '';
                return dateA.toString().compareTo(dateB.toString());
              });

              return ListView.separated(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: docs.length,
                separatorBuilder: (context, index) => const Divider(height: 1, color: Color(0xFFF1F5F9)),
                itemBuilder: (context, index) {
                  final data = docs[index].data() as Map<String, dynamic>;
                  final id = docs[index].id;
                  final status = data['status'] ?? 'queued';
                  
                  Color statusBg = const Color(0xFFFEF9C3), statusFg = const Color(0xFF854D0E);
                  if (status == 'in_progress') { statusBg = const Color(0xFFE0F2FE); statusFg = const Color(0xFF0369A1); }

                  return Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
                    child: Row(
                      children: [
                        Expanded(flex: 2, child: Text(_getCustomerDisplay(data), style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: Color(0xFF0F172A)))),
                        Expanded(flex: 2, child: Text(data['vehicleName'] ?? '', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: Color(0xFF334155)))),
                        Expanded(
                          flex: 2,
                          child: Align(
                            alignment: Alignment.centerLeft,
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                              decoration: BoxDecoration(color: const Color(0xFFE0F2FE), borderRadius: BorderRadius.circular(4)),
                              child: Text(data['serviceName'] ?? '', style: const TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Color(0xFF0369A1))),
                            ),
                          ),
                        ),
                        Expanded(
                          flex: 2,
                          child: Row(
                            children: [
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                decoration: BoxDecoration(color: statusBg, borderRadius: BorderRadius.circular(12)),
                                child: Text(status.toUpperCase(), style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: statusFg)),
                              ),
                            ],
                          ),
                        ),
                        Expanded(
                          flex: 2,
                          child: Align(
                            alignment: Alignment.centerRight,
                            child: ElevatedButton(
                              onPressed: () => _updateBookingStatus(id, status),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: status == 'in_progress' ? const Color(0xFF16A34A) : const Color(0xFF0E7490),
                                foregroundColor: Colors.white,
                                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(4)),
                                elevation: 0,
                              ),
                              child: Text(status == 'in_progress' ? "Complete Wash" : "Start Wash", style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold)),
                            ),
                          ),
                        ),
                      ],
                    ),
                  );
                },
              );
            }
          ),
        ],
      ),
    );
  }

  Widget _buildNewWalkinView() {
    final isReturning = _selectedCustomerId != null;

    return SingleChildScrollView(
      padding: const EdgeInsets.all(32),
      child: Center(
        child: Container(
          width: 500,
          padding: const EdgeInsets.all(32),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: const Color(0xFFE2E8F0)),
            boxShadow: [
              BoxShadow(color: Colors.black.withOpacity(0.05), blurRadius: 10, offset: const Offset(0, 4)),
            ]
          ),
          child: Form(
            key: _bookingFormKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(isReturning ? "Returning Customer" : "New Walk-in", style: const TextStyle(fontSize: 24, fontWeight: FontWeight.bold, color: Color(0xFF0F172A))),
                          const SizedBox(height: 4),
                          Text(isReturning ? "Booking for an existing registered customer." : "Process a new walk-in and collect payment.", style: const TextStyle(fontSize: 13, color: Color(0xFF64748B))),
                        ],
                      ),
                    ),
                    if (isReturning)
                      TextButton.icon(
                        icon: const Icon(Icons.close, color: Colors.red, size: 18),
                        label: const Text("Clear", style: TextStyle(color: Colors.red, fontSize: 13)),
                        onPressed: () {
                          setState(() {
                            _selectedCustomerId = null;
                            _nameCtrl.clear();
                            _emailCtrl.clear();
                            _phoneCtrl.clear();
                            _vehicleNameCtrl.clear();
                            _vehicleColorCtrl.clear();
                          });
                        },
                      )
                  ],
                ),
                const Divider(height: 32, color: Color(0xFFE2E8F0)),
                
                if (_availableServices.isEmpty)
                  const Text("No active services available at this center.", style: TextStyle(color: Colors.red))
                else ...[
                  TextFormField(
                    controller: _nameCtrl,
                    readOnly: isReturning,
                    decoration: InputDecoration(labelText: "Customer Name", border: const OutlineInputBorder(), filled: isReturning, fillColor: isReturning ? Colors.grey[100] : Colors.white),
                    validator: (val) => val == null || val.isEmpty ? "Required field" : null,
                  ),
                  const SizedBox(height: 16),
                  TextFormField(
                    controller: _emailCtrl,
                    readOnly: isReturning,
                    decoration: InputDecoration(labelText: "Email (Optional)", border: const OutlineInputBorder(), filled: isReturning, fillColor: isReturning ? Colors.grey[100] : Colors.white),
                  ),
                  const SizedBox(height: 16),
                  TextFormField(
                    controller: _phoneCtrl,
                    readOnly: isReturning,
                    decoration: InputDecoration(labelText: "Phone Number", border: const OutlineInputBorder(), filled: isReturning, fillColor: isReturning ? Colors.grey[100] : Colors.white),
                    validator: (val) => val == null || val.isEmpty ? "Required field" : null,
                  ),
                  const SizedBox(height: 16),
                  TextFormField(
                    controller: _vehicleNameCtrl,
                    decoration: const InputDecoration(labelText: "Vehicle Model & Plate", border: OutlineInputBorder()),
                    validator: (val) => val == null || val.isEmpty ? "Required field" : null,
                  ),
                  const SizedBox(height: 16),
                  TextFormField(
                    controller: _vehicleColorCtrl,
                    decoration: const InputDecoration(labelText: "Color (e.g. White)", border: OutlineInputBorder()),
                  ),
                  const SizedBox(height: 24),
                  
                  DropdownButtonFormField<Map<String, dynamic>>(
                    value: _selectedService,
                    decoration: const InputDecoration(labelText: "Wash Service", border: OutlineInputBorder()),
                    items: _availableServices.map((s) {
                      return DropdownMenuItem<Map<String, dynamic>>(
                        value: s,
                        child: Text("${s['serviceName']} - \$${s['price']}"),
                      );
                    }).toList(),
                    onChanged: (val) {
                      if (val != null) setState(() => _selectedService = val);
                    },
                  ),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      Expanded(
                        child: DropdownButtonFormField<String>(
                          value: _selectedTimeSlot,
                          items: _todayTimeSlots.map((String slot) {
                            return DropdownMenuItem(value: slot, child: Text(slot));
                          }).toList(),
                          onChanged: (val) => setState(() => _selectedTimeSlot = val!),
                          decoration: const InputDecoration(labelText: "Time Slot (Today Only)", border: OutlineInputBorder()),
                        ),
                      ),
                      const SizedBox(width: 16),
                      Expanded(
                        child: DropdownButtonFormField<String>(
                          value: _paymentMethod,
                          items: ['Cash', 'Card', 'QR'].map((String m) {
                            return DropdownMenuItem(value: m, child: Text(m));
                          }).toList(),
                          onChanged: (val) => setState(() => _paymentMethod = val!),
                          decoration: const InputDecoration(labelText: "Payment Method", border: OutlineInputBorder()),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 32),
                  Container(
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(color: const Color(0xFFF1F5F9), borderRadius: BorderRadius.circular(8)),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text("Total Price:", style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Color(0xFF64748B))),
                        Text("\$${_selectedService?['price'] ?? 0.0}", style: const TextStyle(fontSize: 28, fontWeight: FontWeight.bold, color: Color(0xFF0F172A))),
                      ],
                    ),
                  ),
                  const SizedBox(height: 32),
                  SizedBox(
                    width: double.infinity,
                    height: 50,
                    child: ElevatedButton(
                      onPressed: _submitNewWalkin,
                      style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF0E7490), foregroundColor: Colors.white),
                      child: const Text("CONFIRM & PAY", style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, letterSpacing: 1)),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildCustomersView() {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text("Customer Database", style: TextStyle(fontSize: 26, fontWeight: FontWeight.bold, color: Color(0xFF0F172A))),
          const SizedBox(height: 6),
          const Text("Search existing customers by name, phone, or email to quickly create a booking.", style: TextStyle(fontSize: 13, color: Color(0xFF64748B))),
          const SizedBox(height: 24),
          TextField(
            decoration: InputDecoration(
              hintText: "Search by Name, Email or Phone...",
              prefixIcon: const Icon(Icons.search, color: Color(0xFF94A3B8)),
              filled: true,
              fillColor: Colors.white,
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: const BorderSide(color: Color(0xFFE2E8F0))),
              enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: const BorderSide(color: Color(0xFFE2E8F0))),
            ),
            onChanged: (val) => setState(() => _customerSearchQuery = val.toLowerCase().trim()),
          ),
          const SizedBox(height: 24),
          Container(
            decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(8), border: Border.all(color: const Color(0xFFE2E8F0))),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(
                  color: const Color(0xFFF8FAFC),
                  padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                  child: const Row(
                    children: [
                      Expanded(flex: 2, child: Text("CUSTOMER NAME", style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Color(0xFF64748B)))),
                      Expanded(flex: 2, child: Text("CONTACT INFO", style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Color(0xFF64748B)))),
                      Expanded(flex: 1, child: Align(alignment: Alignment.centerRight, child: Text("ACTIONS", style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Color(0xFF64748B))))),
                    ],
                  ),
                ),
                StreamBuilder<QuerySnapshot>(
                  stream: _db.collection('users').where('role', whereIn: ['customer', 'user']).snapshots(),
                  builder: (context, snapshot) {
                    if (snapshot.hasError) return Padding(padding: const EdgeInsets.all(20), child: Text("Error: ${snapshot.error}", style: const TextStyle(color: Colors.red)));
                    if (snapshot.connectionState == ConnectionState.waiting) return const Padding(padding: EdgeInsets.all(20), child: Center(child: CircularProgressIndicator()));
                    if (!snapshot.hasData || snapshot.data!.docs.isEmpty) return const Padding(padding: EdgeInsets.all(20), child: Text("No customers found in database."));

                    var docs = snapshot.data!.docs.where((doc) {
                      final d = doc.data() as Map<String, dynamic>;
                      
                      // Filter out staff/admins
                      final role = (d['role'] ?? '').toString().toLowerCase();
                      if (role == 'admin' || role == 'moderator' || role == 'staff') return false;
                      
                      final cId = d['centerId'];
                      if (cId != null && cId.toString().isNotEmpty && cId != _centerId) return false;
                      
                      if (_customerSearchQuery.isEmpty) return true;
                      
                      final name = (d['name'] ?? d['fullName'] ?? '').toString().toLowerCase();
                      final email = (d['email'] ?? '').toString().toLowerCase();
                      final phone = (d['phone'] ?? d['phoneNumber'] ?? '').toString().toLowerCase();
                      return name.contains(_customerSearchQuery) || email.contains(_customerSearchQuery) || phone.contains(_customerSearchQuery);
                    }).toList();

                    if (docs.isEmpty) return const Padding(padding: EdgeInsets.all(20), child: Text("No matching customers."));

                    return ListView.separated(
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      itemCount: docs.length,
                      separatorBuilder: (context, index) => const Divider(height: 1, color: Color(0xFFF1F5F9)),
                      itemBuilder: (context, index) {
                        final d = docs[index].data() as Map<String, dynamic>;
                        final name = d['name'] ?? d['fullName'] ?? 'Unknown Name';
                        final email = d['email'] ?? '';
                        final phone = d['phone'] ?? d['phoneNumber'] ?? '';
                        final uid = docs[index].id;

                        return Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
                          child: Row(
                            children: [
                              Expanded(
                                flex: 2, 
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(name, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: Color(0xFF0F172A))),
                                    FutureBuilder<QuerySnapshot>(
                                      future: _db.collection('bookings').where('customerId', isEqualTo: uid).get(),
                                      builder: (context, bSnap) {
                                        if (bSnap.connectionState == ConnectionState.waiting) {
                                          return const Padding(padding: EdgeInsets.only(top: 4), child: Text("Checking bookings...", style: TextStyle(fontSize: 10, color: Colors.grey)));
                                        }
                                        if (bSnap.hasError) {
                                          return const SizedBox.shrink();
                                        }
                                        if (!bSnap.hasData || bSnap.data!.docs.isEmpty) return const SizedBox.shrink();
                                        
                                        final docs = bSnap.data!.docs;
                                        Map<String, dynamic>? activeBooking;
                                        for (var doc in docs) {
                                          final bd = doc.data() as Map<String, dynamic>;
                                          final st = bd['status'];
                                          if (st == 'pending' || st == 'queued' || st == 'in_progress') {
                                            activeBooking = bd;
                                            break;
                                          }
                                        }
                                        
                                        if (activeBooking == null) return const SizedBox.shrink();

                                        final status = activeBooking['status']?.toString().toUpperCase() ?? '';
                                        final service = activeBooking['serviceName'] ?? 'Service';
                                        return Container(
                                          margin: const EdgeInsets.only(top: 6),
                                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                          decoration: BoxDecoration(color: const Color(0xFFE0F2FE), borderRadius: BorderRadius.circular(4)),
                                          child: Text("Active: $service ($status)", style: const TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Color(0xFF0369A1))),
                                        );
                                      }
                                    ),
                                  ],
                                )
                              ),
                              Expanded(
                                flex: 2, 
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    if (email.isNotEmpty) Text(email, style: const TextStyle(fontSize: 12, color: Color(0xFF475569))),
                                    if (phone.isNotEmpty) Text(phone, style: const TextStyle(fontSize: 12, color: Color(0xFF475569))),
                                  ],
                                )
                              ),
                              Expanded(
                                flex: 1,
                                child: Align(
                                  alignment: Alignment.centerRight,
                                  child: ElevatedButton(
                                    onPressed: () async {
                                      // Pre-fill form
                                      _nameCtrl.text = name;
                                      _emailCtrl.text = email;
                                      _phoneCtrl.text = phone;
                                      
                                      // Try to fetch their vehicle (wrapped in try/catch to avoid Staff permission-denied crashes)
                                      try {
                                        final vSnap = await _db.collection('vehicles').where('ownerId', isEqualTo: uid).limit(1).get();
                                        if (vSnap.docs.isNotEmpty) {
                                          final vData = vSnap.docs.first.data();
                                          _vehicleNameCtrl.text = "${vData['make'] ?? ''} ${vData['model'] ?? ''} (${vData['plateNumber'] ?? ''})".trim();
                                          _vehicleColorCtrl.text = vData['color'] ?? '';
                                        } else {
                                          _vehicleNameCtrl.text = '';
                                          _vehicleColorCtrl.text = '';
                                        }
                                      } catch (e) {
                                        _vehicleNameCtrl.text = '';
                                        _vehicleColorCtrl.text = '';
                                        print("Could not fetch vehicles (likely rules block): $e");
                                      }
                                      
                                      setState(() {
                                        _selectedCustomerId = uid;
                                        _selectedTimeSlot = "Now (Instant)";
                                        _paymentMethod = 'Cash';
                                        _currentView = "NewBooking";
                                      });
                                    },
                                    style: ElevatedButton.styleFrom(
                                      backgroundColor: const Color(0xFF0EA5E9),
                                      foregroundColor: Colors.white,
                                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                                      elevation: 0,
                                    ),
                                    child: const Text("Book", style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        );
                      },
                    );
                  }
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSettingsView() {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(32),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text("Staff Profile Settings", style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold, color: Color(0xFF0F172A))),
          const SizedBox(height: 24),
          Container(
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(8), border: Border.all(color: const Color(0xFFE2E8F0))),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    CircleAvatar(
                      radius: 40,
                      backgroundColor: const Color(0xFFE2E8F0),
                      backgroundImage: _profileImageUrl != null && _profileImageUrl!.isNotEmpty ? NetworkImage(_profileImageUrl!) : null,
                      child: _profileImageUrl == null || _profileImageUrl!.isEmpty ? const Icon(Icons.person, size: 40, color: Color(0xFF94A3B8)) : null,
                    ),
                    const SizedBox(width: 20),
                    OutlinedButton.icon(
                      onPressed: _pickAndUploadImage,
                      icon: const Icon(Icons.upload),
                      label: const Text("Upload Image"),
                    )
                  ],
                ),
                const SizedBox(height: 24),
                TextField(
                  decoration: const InputDecoration(labelText: "Email"),
                  controller: TextEditingController(text: _staffEmail),
                  onChanged: (val) => _staffEmail = val,
                ),
                const SizedBox(height: 16),
                TextField(
                  decoration: const InputDecoration(labelText: "Phone Number"),
                  controller: TextEditingController(text: _staffPhone),
                  onChanged: (val) => _staffPhone = val,
                ),
                const SizedBox(height: 24),
                ElevatedButton(
                  onPressed: _updateStaffProfile,
                  style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF0E7490), foregroundColor: Colors.white),
                  child: const Text("SAVE CHANGES"),
                ),
              ],
            ),
          )
        ],
      ),
    );
  }

  Widget _buildBottomStatusBar() {
    return Container(
      height: 28,
      color: const Color(0xFF0F172A),
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: const Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(
            children: [
              Icon(Icons.circle, size: 8, color: Color(0xFF10B981)),
              SizedBox(width: 6),
              Text("TERMINAL ACTIVE  •  SYSTEM ONLINE", style: TextStyle(fontSize: 9, color: Colors.white70, fontWeight: FontWeight.bold, letterSpacing: 0.5)),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildCastingRow(Map<String, dynamic> data) {
    final vehicleName = data['vehicleName']?.toString().toUpperCase() ?? 'UNKNOWN';
    final serviceName = data['serviceName']?.toString().toUpperCase() ?? '';
    final status = data['status'] ?? 'queued';
    
    String displayStatus = 'WAITING';
    Color statusColor = const Color(0xFFFACC15);
    Color statusBgColor = const Color(0x33FACC15);
    
    if (status == 'in_progress') {
      displayStatus = 'WASHING NOW';
      statusColor = const Color(0xFF38BDF8);
      statusBgColor = const Color(0x3338BDF8);
    } else if (status == 'completed') {
      displayStatus = 'READY';
      statusColor = const Color(0xFF4ADE80);
      statusBgColor = const Color(0x334ADE80);
    }

    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 24),
      decoration: BoxDecoration(
        color: const Color(0xFF1E293B),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFF334155)),
      ),
      child: Row(
        children: [
          Expanded(
            flex: 2, 
            child: Text(
              vehicleName, 
              style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w800, color: Colors.white, letterSpacing: 1)
            )
          ),
          Expanded(
            flex: 2, 
            child: Text(
              _getCustomerDisplay(data).toUpperCase(), 
              style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w600, color: Color(0xFFCBD5E1))
            )
          ),
          Expanded(
            flex: 2, 
            child: Text(
              serviceName, 
              style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w600, color: Color(0xFF94A3B8))
            )
          ),
          Expanded(
            flex: 2, 
            child: Align(
              alignment: Alignment.centerRight,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
                decoration: BoxDecoration(
                  color: statusBgColor,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: statusColor.withOpacity(0.5)),
                ),
                child: Text(
                  displayStatus, 
                  style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900, color: statusColor, letterSpacing: 2)
                ),
              ),
            )
          ),
        ],
      ),
    );
  }

  Widget _buildScreenCastingFullscreen() {
    return Scaffold(
      backgroundColor: const Color(0xFF020617), // Deep dark airport board
      body: Stack(
        children: [
          Padding(
            padding: const EdgeInsets.all(48.0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Row(
                      children: [
                        if (_logoUrl != null && _logoUrl!.isNotEmpty)
                          CircleAvatar(radius: 24, backgroundImage: NetworkImage(_logoUrl!), backgroundColor: Colors.transparent)
                        else
                          const Icon(Icons.local_car_wash, color: Color(0xFF38BDF8), size: 48),
                        const SizedBox(width: 20),
                        Text(
                          "${_platformName.toUpperCase()} LIVE QUEUE",
                          style: const TextStyle(fontSize: 36, fontWeight: FontWeight.w900, color: Colors.white, letterSpacing: 3),
                        ),
                      ],
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                      decoration: BoxDecoration(color: const Color(0xFF1E293B), borderRadius: BorderRadius.circular(30), border: Border.all(color: const Color(0xFF334155))),
                      child: const Row(
                        children: [
                          Icon(Icons.circle, color: Colors.redAccent, size: 12),
                          SizedBox(width: 8),
                          Text("LIVE NOW", style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, letterSpacing: 2)),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 48),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 16),
                  decoration: const BoxDecoration(
                    color: Color(0xFF0F172A),
                    border: Border(bottom: BorderSide(color: Color(0xFF1E293B), width: 2)),
                  ),
                  child: const Row(
                    children: [
                      Expanded(flex: 2, child: Text("VEHICLE", style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Color(0xFF64748B), letterSpacing: 2))),
                      Expanded(flex: 2, child: Text("CUSTOMER", style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Color(0xFF64748B), letterSpacing: 2))),
                      Expanded(flex: 2, child: Text("SERVICE", style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Color(0xFF64748B), letterSpacing: 2))),
                      Expanded(flex: 2, child: Align(alignment: Alignment.centerRight, child: Text("STATUS", style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Color(0xFF64748B), letterSpacing: 2)))),
                    ],
                  ),
                ),
                Expanded(
                  child: StreamBuilder<QuerySnapshot>(
                    stream: _db.collection('bookings')
                      .where('centerId', isEqualTo: _centerId)
                      .where('status', whereIn: ['pending', 'queued', 'in_progress', 'completed'])
                      .snapshots(),
                    builder: (context, snapshot) {
                      if (!snapshot.hasData) return const Center(child: CircularProgressIndicator(color: Color(0xFF38BDF8)));
                      
                      var docs = snapshot.data!.docs;
                      final now = DateTime.now();
                      
                      List<DocumentSnapshot> mainDocs = [];
                      List<DocumentSnapshot> waitingDocs = [];
                      
                      for (var doc in docs) {
                        final d = doc.data() as Map<String, dynamic>;
                        final status = d['status'];
                        if (status == 'completed') {
                           final bdRaw = d['bookingDate'];
                           if (bdRaw != null) {
                             DateTime dt;
                             if (bdRaw is Timestamp) dt = bdRaw.toDate();
                             else dt = DateTime.tryParse(bdRaw.toString()) ?? now;
                             if (now.difference(dt).inHours <= 2) mainDocs.add(doc);
                           }
                        } else if (status == 'in_progress') {
                          mainDocs.add(doc);
                        } else if (status == 'queued' || status == 'pending') {
                          waitingDocs.add(doc);
                        }
                      }
                      
                      // Sort main docs: In Progress (Top), Completed (Bottom)
                      mainDocs.sort((a, b) {
                         final statA = (a.data() as Map)['status'] ?? '';
                         final statB = (b.data() as Map)['status'] ?? '';
                         if (statA == statB) {
                           final dateA = (a.data() as Map)['bookingDate'] ?? '';
                           final dateB = (b.data() as Map)['bookingDate'] ?? '';
                           return dateA.toString().compareTo(dateB.toString());
                         }
                         if (statA == 'in_progress') return -1;
                         return 1;
                      });
                      
                      // Sort waiting docs by booking date (oldest first)
                      waitingDocs.sort((a, b) {
                         final dateA = (a.data() as Map)['bookingDate'] ?? '';
                         final dateB = (b.data() as Map)['bookingDate'] ?? '';
                         return dateA.toString().compareTo(dateB.toString());
                      });
                      
                      // Limit waiting to 4
                      if (waitingDocs.length > 4) {
                        waitingDocs = waitingDocs.sublist(0, 4);
                      }
                      
                      List<Widget> listItems = [];
                      
                      // MAIN SECTION
                      if (mainDocs.isNotEmpty) {
                         listItems.addAll(mainDocs.map((d) => _buildCastingRow(d.data() as Map<String, dynamic>)));
                      } else {
                         listItems.add(const Padding(padding: EdgeInsets.all(24), child: Center(child: Text("NO VEHICLES IN PROGRESS", style: TextStyle(color: Color(0xFF475569), fontSize: 20, fontWeight: FontWeight.bold)))));
                      }
                      
                      listItems.add(const SizedBox(height: 32));
                      
                      // WAITING SECTION HEADER
                      listItems.add(
                        Container(
                           margin: const EdgeInsets.only(bottom: 16),
                           padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 16),
                           decoration: const BoxDecoration(
                             color: Color(0xFF0F172A),
                             border: Border(bottom: BorderSide(color: Color(0xFF1E293B), width: 2)),
                           ),
                           child: const Row(
                             children: [
                               Expanded(flex: 2, child: Text("UP NEXT (WAITING)", style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Color(0xFF38BDF8), letterSpacing: 2))),
                               Expanded(flex: 2, child: Text("CUSTOMER", style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Color(0xFF64748B), letterSpacing: 2))),
                               Expanded(flex: 2, child: Text("SERVICE", style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Color(0xFF64748B), letterSpacing: 2))),
                               Expanded(flex: 2, child: Align(alignment: Alignment.centerRight, child: Text("STATUS", style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Color(0xFF64748B), letterSpacing: 2)))),
                             ],
                           ),
                        )
                      );
                      
                      if (waitingDocs.isNotEmpty) {
                         listItems.addAll(waitingDocs.map((d) => _buildCastingRow(d.data() as Map<String, dynamic>)));
                      } else {
                         listItems.add(const Padding(padding: EdgeInsets.all(24), child: Center(child: Text("NO VEHICLES WAITING", style: TextStyle(color: Color(0xFF475569), fontSize: 20, fontWeight: FontWeight.bold)))));
                      }

                      return ListView(
                        padding: const EdgeInsets.only(top: 16),
                        children: listItems,
                      );
                    }
                  ),
                ),
              ],
            ),
          ),
          Positioned(
            bottom: 24,
            right: 24,
            child: IconButton(
              icon: const Icon(Icons.fullscreen_exit, color: Color(0xFF64748B), size: 32),
              onPressed: () => setState(() => _currentView = "Dashboard"),
              tooltip: "Exit Screen Casting",
            ),
          )
        ],
      ),
    );
  }
}
