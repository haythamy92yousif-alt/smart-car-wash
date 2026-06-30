import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../widgets/dashboard_layout.dart';
import '../../widgets/top_profile_bar.dart';

class BillingScreen extends StatefulWidget {
  const BillingScreen({super.key});

  @override
  State<BillingScreen> createState() => _BillingScreenState();
}

class _BillingScreenState extends State<BillingScreen> {
  final FirebaseFirestore _db = FirebaseFirestore.instance;
  final FirebaseAuth _auth = FirebaseAuth.instance;

  List<Map<String, dynamic>> _vehicles = [];
  String? _selectedVehicleName;
  List<Map<String, dynamic>> _bookings = [];
  bool _isLoadingVehicles = true;
  bool _isLoadingBookings = false;

  @override
  void initState() {
    super.initState();
    _fetchVehicles();
  }

  Future<void> _fetchVehicles() async {
    final user = _auth.currentUser;
    if (user != null) {
      try {
        final query = await _db.collection('vehicles').where('ownerId', isEqualTo: user.uid).get();
        final vehicles = query.docs.map((d) {
          final data = d.data();
          data['id'] = d.id;
          return data;
        }).toList();
        
        if (mounted) {
          setState(() {
            _vehicles = vehicles;
            _isLoadingVehicles = false;
            if (_vehicles.isNotEmpty) {
              _selectedVehicleName = _vehicles.first['vehicleName'];
              _fetchBookingsForVehicle(_selectedVehicleName!);
            }
          });
        }
      } catch (e) {
        debugPrint("Error fetching vehicles: $e");
        if (mounted) setState(() => _isLoadingVehicles = false);
      }
    }
  }

  Future<void> _fetchBookingsForVehicle(String vehicleName) async {
    setState(() => _isLoadingBookings = true);
    final user = _auth.currentUser;
    if (user != null) {
      try {
        final query = await _db.collection('bookings')
            .where('customerId', isEqualTo: user.uid)
            .get();
            
        final bookings = query.docs
            .map((d) {
              final data = d.data();
              data['id'] = d.id;
              return data;
            })
            .where((b) => b['vehicleName'] == vehicleName)
            .toList();
        
        bookings.sort((a, b) {
          final dateA = a['bookingDate']?.toString() ?? '';
          final dateB = b['bookingDate']?.toString() ?? '';
          return dateB.compareTo(dateA);
        });
        
        if (mounted) {
          setState(() {
            _bookings = bookings;
            _isLoadingBookings = false;
          });
        }
      } catch (e) {
        debugPrint("Error fetching bookings: $e");
        if (mounted) setState(() => _isLoadingBookings = false);
      }
    }
  }

  void _showBookingDetails(Map<String, dynamic> booking) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => _buildBookingDetailsSheet(booking),
    );
  }

  Widget _buildBookingDetailsSheet(Map<String, dynamic> booking) {
    DateTime? d;
    final bDateRaw = booking['bookingDate'];
    if (bDateRaw != null) {
      if (bDateRaw is Timestamp) {
        d = bDateRaw.toDate();
      } else {
        d = DateTime.tryParse(bDateRaw.toString());
      }
    }
    
    String formattedDate = "Unknown Date";
    String formattedTime = "";
    if (d != null) {
      const months = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"];
      formattedDate = "${months[d.month - 1]} ${d.day}, ${d.year}";
      int hour = d.hour > 12 ? d.hour - 12 : (d.hour == 0 ? 12 : d.hour);
      String amPm = d.hour >= 12 ? "PM" : "AM";
      formattedTime = "$hour:${d.minute.toString().padLeft(2, '0')} $amPm";
    }

    final amountVal = booking['totalAmount'] ?? booking['price'] ?? 0.0;
    final amountStr = "\$${double.tryParse(amountVal.toString())?.toStringAsFixed(2) ?? '0.00'}";
    final statusStr = (booking['status'] ?? 'COMPLETED').toString().toUpperCase();
    final paymentMethod = booking['paymentMethod'] ?? 'Card';
    final serviceName = booking['serviceName'] ?? 'Standard Wash';

    return Container(
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      padding: const EdgeInsets.all(32),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                "Booking Receipt",
                style: GoogleFonts.inter(
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                  color: const Color(0xFF0F172A),
                ),
              ),
              IconButton(
                icon: const Icon(Icons.close, color: Color(0xFF64748B)),
                onPressed: () => Navigator.pop(context),
              ),
            ],
          ),
          const SizedBox(height: 24),
          _buildDetailRow("Service", serviceName),
          const Divider(height: 24, color: Color(0xFFE2E8F0)),
          _buildDetailRow("Date", formattedDate),
          const Divider(height: 24, color: Color(0xFFE2E8F0)),
          _buildDetailRow("Time", formattedTime),
          const Divider(height: 24, color: Color(0xFFE2E8F0)),
          _buildDetailRow("Status", statusStr),
          const Divider(height: 24, color: Color(0xFFE2E8F0)),
          _buildDetailRow("Payment Method", paymentMethod),
          const SizedBox(height: 32),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: const Color(0xFFF8FAFC),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  "Total Amount",
                  style: GoogleFonts.inter(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: const Color(0xFF0F172A),
                  ),
                ),
                Text(
                  amountStr,
                  style: GoogleFonts.inter(
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                    color: const Color(0xFF0284C7),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 32),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton(
              onPressed: () => Navigator.pop(context),
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF0F172A),
                padding: const EdgeInsets.symmetric(vertical: 16),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
              ),
              child: const Text("Close", style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
            ),
          ),
          const SizedBox(height: 16),
        ],
      ),
    );
  }

  Widget _buildDetailRow(String label, String value) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          label,
          style: GoogleFonts.inter(fontSize: 14, color: const Color(0xFF64748B)),
        ),
        Text(
          value,
          style: GoogleFonts.inter(
            fontSize: 14,
            fontWeight: FontWeight.w600,
            color: const Color(0xFF0F172A),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDesktop = MediaQuery.of(context).size.width >= 768;

    return DashboardLayout(
      currentRoute: '/billing',
      child: Scaffold(
        backgroundColor: const Color(0xFFF8FAFC),
        appBar: isDesktop ? AppBar(
          backgroundColor: Colors.white,
          elevation: 0,
          actions: const [TopProfileBar()],
        ) : AppBar(
          backgroundColor: Colors.white,
          elevation: 0,
          iconTheme: const IconThemeData(color: Color(0xFF0F172A)),
          title: Text(
            "Billing & History",
            style: GoogleFonts.inter(color: const Color(0xFF0F172A), fontWeight: FontWeight.bold, fontSize: 16),
          ),
        ),
        body: _isLoadingVehicles
            ? const Center(child: CircularProgressIndicator())
            : SingleChildScrollView(
                padding: EdgeInsets.symmetric(
                  horizontal: isDesktop ? 48.0 : 16.0, 
                  vertical: 24.0
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (isDesktop)
                      Text(
                        "Billing & History",
                        style: GoogleFonts.inter(
                          fontSize: 28,
                          fontWeight: FontWeight.bold,
                          color: const Color(0xFF0F172A),
                        ),
                      ),
                    if (isDesktop) const SizedBox(height: 8),
                    Text(
                      "Select your vehicle to view its billing and booking history.",
                      style: GoogleFonts.inter(fontSize: 14, color: const Color(0xFF64748B)),
                    ),
                    const SizedBox(height: 32),
                    
                    if (_vehicles.isEmpty)
                      Container(
                        padding: const EdgeInsets.all(24),
                        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(8)),
                        child: const Text("No vehicles found. Please add a vehicle first."),
                      )
                    else ...[
                      Text(
                        "Select Vehicle",
                        style: GoogleFonts.inter(
                          fontSize: 14,
                          fontWeight: FontWeight.bold,
                          color: const Color(0xFF0F172A),
                        ),
                      ),
                      const SizedBox(height: 12),
                      Container(
                        height: 120,
                        child: ListView.separated(
                          scrollDirection: Axis.horizontal,
                          itemCount: _vehicles.length,
                          separatorBuilder: (context, index) => const SizedBox(width: 16),
                          itemBuilder: (context, index) {
                            final v = _vehicles[index];
                            final isSelected = _selectedVehicleName == v['vehicleName'];
                            return GestureDetector(
                              onTap: () {
                                setState(() {
                                  _selectedVehicleName = v['vehicleName'];
                                });
                                _fetchBookingsForVehicle(v['vehicleName']);
                              },
                              child: Container(
                                width: 140,
                                padding: const EdgeInsets.all(16),
                                decoration: BoxDecoration(
                                  color: isSelected ? const Color(0xFF38BDF8) : Colors.white,
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(
                                    color: isSelected ? const Color(0xFF38BDF8) : const Color(0xFFE2E8F0),
                                  ),
                                  boxShadow: isSelected
                                      ? [BoxShadow(color: const Color(0xFF38BDF8).withOpacity(0.3), blurRadius: 8, offset: const Offset(0, 4))]
                                      : null,
                                ),
                                child: Column(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Icon(
                                      Icons.directions_car_outlined,
                                      size: 32,
                                      color: isSelected ? Colors.white : const Color(0xFF64748B),
                                    ),
                                    const SizedBox(height: 12),
                                    Text(
                                      v['vehicleName'] ?? 'Vehicle',
                                      textAlign: TextAlign.center,
                                      style: GoogleFonts.inter(
                                        fontSize: 13,
                                        fontWeight: FontWeight.bold,
                                        color: isSelected ? Colors.white : const Color(0xFF0F172A),
                                      ),
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ],
                                ),
                              ),
                            );
                          },
                        ),
                      ),
                      const SizedBox(height: 32),
                      
                      Text(
                        "Bookings for $_selectedVehicleName",
                        style: GoogleFonts.inter(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                          color: const Color(0xFF0F172A),
                        ),
                      ),
                      const SizedBox(height: 16),
                      
                      if (_isLoadingBookings)
                        const Padding(padding: EdgeInsets.all(32), child: Center(child: CircularProgressIndicator()))
                      else if (_bookings.isEmpty)
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(32),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: const Color(0xFFE2E8F0)),
                          ),
                          child: const Center(
                            child: Text("No bookings found for this vehicle.", style: TextStyle(color: Color(0xFF64748B))),
                          ),
                        )
                      else
                        ListView.separated(
                          shrinkWrap: true,
                          physics: const NeverScrollableScrollPhysics(),
                          itemCount: _bookings.length,
                          separatorBuilder: (context, index) => const SizedBox(height: 12),
                          itemBuilder: (context, index) {
                            final booking = _bookings[index];
                            
                            DateTime? d;
                            final bDateRaw = booking['bookingDate'];
                            if (bDateRaw != null) {
                              if (bDateRaw is Timestamp) d = bDateRaw.toDate();
                              else d = DateTime.tryParse(bDateRaw.toString());
                            }
                            String dateStr = "Unknown";
                            if (d != null) dateStr = "${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}";

                            final statusStr = (booking['status'] ?? 'COMPLETED').toString().toUpperCase();
                            Color statusColor = const Color(0xFF10B981);
                            Color statusBg = const Color(0xFFD1FAE5);
                            if (statusStr == 'PENDING' || statusStr == 'QUEUED') {
                              statusColor = const Color(0xFFF59E0B);
                              statusBg = const Color(0xFFFEF3C7);
                            }

                            final amountVal = booking['totalAmount'] ?? booking['price'] ?? 0.0;
                            final amountStr = "\$${double.tryParse(amountVal.toString())?.toStringAsFixed(2) ?? '0.00'}";

                            return GestureDetector(
                              onTap: () => _showBookingDetails(booking),
                              child: Container(
                                padding: const EdgeInsets.all(16),
                                decoration: BoxDecoration(
                                  color: Colors.white,
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(color: const Color(0xFFE2E8F0)),
                                ),
                                child: Row(
                                  children: [
                                    Container(
                                      padding: const EdgeInsets.all(10),
                                      decoration: BoxDecoration(
                                        color: const Color(0xFFF1F5F9),
                                        borderRadius: BorderRadius.circular(8),
                                      ),
                                      child: const Icon(Icons.receipt_long_outlined, color: Color(0xFF475569)),
                                    ),
                                    const SizedBox(width: 16),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            booking['serviceName'] ?? 'Service',
                                            style: GoogleFonts.inter(fontWeight: FontWeight.bold, fontSize: 14),
                                          ),
                                          const SizedBox(height: 4),
                                          Text(
                                            dateStr,
                                            style: GoogleFonts.inter(color: const Color(0xFF64748B), fontSize: 12),
                                          ),
                                        ],
                                      ),
                                    ),
                                    Column(
                                      crossAxisAlignment: CrossAxisAlignment.end,
                                      children: [
                                        Text(
                                          amountStr,
                                          style: GoogleFonts.inter(fontWeight: FontWeight.bold, fontSize: 14),
                                        ),
                                        const SizedBox(height: 4),
                                        Container(
                                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                          decoration: BoxDecoration(color: statusBg, borderRadius: BorderRadius.circular(4)),
                                          child: Text(
                                            statusStr,
                                            style: GoogleFonts.inter(fontSize: 10, fontWeight: FontWeight.bold, color: statusColor),
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(width: 8),
                                    const Icon(Icons.chevron_right, color: Color(0xFFCBD5E1)),
                                  ],
                                ),
                              ),
                            );
                          },
                        ),
                    ],
                  ],
                ),
              ),
      ),
    );
  }
}
