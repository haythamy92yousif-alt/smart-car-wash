import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'dart:convert';
import 'dart:typed_data';
import '../../widgets/dashboard_layout.dart';
import 'checkout_screen.dart';
import 'dashboard_screen.dart';
import 'package:google_fonts/google_fonts.dart';

class BookServiceScreen extends StatefulWidget {
  final Map<String, dynamic>? rescheduleBooking;
  const BookServiceScreen({super.key, this.rescheduleBooking});

  @override
  State<BookServiceScreen> createState() => _BookServiceScreenState();
}

class _BookServiceScreenState extends State<BookServiceScreen> {
  final FirebaseFirestore _db = FirebaseFirestore.instance;
  final FirebaseAuth _auth = FirebaseAuth.instance;

  List<Map<String, dynamic>> _services = [];
  List<Map<String, dynamic>> _vehicles = [];
  bool _isLoading = true;
  String? _selectedServiceId;
  String? _selectedVehicleId;
  String _selectedTime = '09:30 AM';
  DateTime _selectedDate = DateTime.now();
  bool _isCheckingAvailability = false;

  bool get _isRescheduling => widget.rescheduleBooking != null;

  // True when the selected date is today.
  bool get _isToday {
    final now = DateTime.now();
    return _selectedDate.year == now.year &&
           _selectedDate.month == now.month &&
           _selectedDate.day == now.day;
  }

  // Parses a time string like "09:30 AM" into a DateTime on today's date.
  DateTime _parseSlotTime(String time) {
    final parts   = time.split(' ');
    final hhmm    = parts[0].split(':');
    int hour      = int.parse(hhmm[0]);
    final minute  = int.parse(hhmm[1]);
    final isPM    = parts[1] == 'PM';
    if (isPM && hour != 12) hour += 12;
    if (!isPM && hour == 12) hour = 0;
    final now = DateTime.now();
    return DateTime(now.year, now.month, now.day, hour, minute);
  }

  // A slot is past when it's today AND the slot time is less than 30 min away.
  bool _isSlotPast(String time) {
    if (!_isToday) return false;
    return _parseSlotTime(time)
        .isBefore(DateTime.now().add(const Duration(minutes: 30)));
  }

  // Final validation before proceeding to checkout or rescheduling.
  bool _validateBooking() {
    if (_vehicles.isEmpty) {
      _showError('Please add a vehicle before booking.');
      return false;
    }
    if (_selectedVehicleId == null) {
      _showError('Please select a vehicle.');
      return false;
    }
    if (_services.isEmpty || _selectedServiceId == null) {
      _showError('No services are currently available. Please try again later.');
      return false;
    }
    if (_isSlotPast(_selectedTime)) {
      _showError(
        'This time slot has already passed. Please select a time at least 30 minutes from now.',
        isWarning: true,
      );
      return false;
    }
    return true;
  }

  void _showError(String message, {bool isWarning = false}) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(message),
      backgroundColor: isWarning ? Colors.orange : Colors.red,
      duration: const Duration(seconds: 4),
    ));
  }

  // Combines the selected date with the selected time slot into a real DateTime.
  DateTime _buildSelectedDateTime() {
    final t = _parseSlotTime(_selectedTime);
    return DateTime(_selectedDate.year, _selectedDate.month, _selectedDate.day, t.hour, t.minute);
  }

  // Re-validates against live Firestore data right before booking/rescheduling.
  // Catches cases where the service/center/vehicle changed after this screen
  // was first loaded. Returns an error message, or null if everything is OK.
  // Final capacity enforcement (double-booking) happens transactionally in
  // checkout_screen.dart / _confirmReschedule — this is a fast UX pre-check.
  Future<String?> _runPreBookingChecks() async {
    final user = _auth.currentUser;
    if (user == null) return 'Please log in to continue.';

    // 1. Vehicle still exists — list query is safe even if the doc was deleted
    //    (a deleted doc simply won't appear, no permission error).
    final freshVehicles = await _db
        .collection('vehicles')
        .where('ownerId', isEqualTo: user.uid)
        .get();
    final vehicleStillExists =
        freshVehicles.docs.any((d) => d.id == _selectedVehicleId);
    if (!vehicleStillExists) {
      return 'This vehicle is no longer available. Please select another vehicle.';
    }

    // 2. Service still active
    final serviceDoc =
        await _db.collection('services').doc(_selectedServiceId).get();
    if (!serviceDoc.exists ||
        serviceDoc.data()?['availabilityStatus'] != 'available') {
      return 'This service is no longer available. Please choose another service.';
    }

    // 3. Center still active
    final userDoc = await _db.collection('users').doc(user.uid).get();
    String? centerId = userDoc.data()?['centerId'];
    if (centerId == null || centerId.toString().isEmpty) {
      centerId = serviceDoc.data()?['centerId'];
    }
    if (centerId == null || centerId.toString().isEmpty) {
      return 'Unable to determine the car wash center for this service.';
    }
    final centerDoc =
        await _db.collection('car_wash_centers').doc(centerId).get();
    if (!centerDoc.exists || centerDoc.data()?['centerStatus'] != 'Online') {
      return 'This car wash center is currently unavailable. Please try another time.';
    }

    return null;
  }

  String _slotLockId(String centerId, String slotIso) {
    return '${centerId}_${slotIso.replaceAll(RegExp(r'[:.]'), '-')}';
  }

  // Releases the old slot_locks counter and claims the new one, then updates
  // the booking document — all inside one transaction so capacity checks on
  // the new slot can never race with another customer's booking.
  Future<String?> _confirmReschedule() async {
    final booking = widget.rescheduleBooking!;
    final String? centerId = booking['centerId']?.toString();
    final String? oldSlotIso = booking['bookingDate']?.toString();
    final newSlotIso = _buildSelectedDateTime().toIso8601String();

    if (centerId == null || centerId.isEmpty) {
      return 'Could not determine the car wash center for this booking.';
    }

    final newLockRef =
        _db.collection('slot_locks').doc(_slotLockId(centerId, newSlotIso));
    final oldLockRef = (oldSlotIso != null && oldSlotIso.isNotEmpty)
        ? _db.collection('slot_locks').doc(_slotLockId(centerId, oldSlotIso))
        : null;
    final bookingRef = _db.collection('bookings').doc(booking['id']);

    try {
      await _db.runTransaction((txn) async {
        final centerSnap =
            await txn.get(_db.collection('car_wash_centers').doc(centerId));
        final totalBays = (centerSnap.data()?['totalBays'] as int?) ?? 1;

        final newLockSnap = await txn.get(newLockRef);
        final newCount =
            newLockSnap.exists ? (newLockSnap.data()?['count'] as int? ?? 0) : 0;

        // Same slot picked again — nothing to release/claim, just update status.
        final isSameSlot = oldSlotIso == newSlotIso;
        if (!isSameSlot && newCount >= totalBays) {
          throw Exception('SLOT_FULL');
        }

        DocumentSnapshot? oldLockSnap;
        if (!isSameSlot && oldLockRef != null) {
          oldLockSnap = await txn.get(oldLockRef);
        }

        if (!isSameSlot) {
          if (newLockSnap.exists) {
            txn.update(newLockRef, {'count': newCount + 1});
          } else {
            txn.set(newLockRef, {
              'centerId': centerId,
              'bookingDate': newSlotIso,
              'count': 1,
            });
          }
          if (oldLockSnap != null && oldLockSnap.exists) {
            final oldCount = (oldLockSnap.data() as Map<String, dynamic>?)?['count'] as int? ?? 0;
            if (oldCount > 0) {
              txn.update(oldLockRef!, {'count': oldCount - 1});
            }
          }
        }

        txn.update(bookingRef, {
          'bookingDate': newSlotIso,
          'status': 'pending',
        });
      });
      return null;
    } catch (e) {
      if (e.toString().contains('SLOT_FULL')) {
        return 'This time slot is fully booked at the selected center. Please choose another time.';
      }
      return 'Could not reschedule the booking. Please try again.';
    }
  }

  @override
  void initState() {
    super.initState();
    _fetchServices();
  }

  Future<void> _fetchServices() async {
    final user = _auth.currentUser;
    if (user != null) {
      final userDoc = await _db.collection('users').doc(user.uid).get();
      final centerId = userDoc.data()?['centerId'];
      
      Query query = _db.collection('services').where('availabilityStatus', isEqualTo: 'available');
      if (centerId != null && centerId.toString().isNotEmpty) {
        query = query.where('centerId', isEqualTo: centerId);
      }
      
      final snap = await query.get();
      
      final vSnap = await _db.collection('vehicles').where('ownerId', isEqualTo: user.uid).get();
      final vehiclesList = vSnap.docs.map((e) {
        var d = e.data();
        d['id'] = e.id;
        return d;
      }).toList();

      if (mounted) {
        setState(() {
          _services = snap.docs.map((e) {
            var data = e.data() as Map<String, dynamic>;
            data['id'] = e.id;
            return data;
          }).toList();
          
          if (_services.isNotEmpty) {
            _selectedServiceId = _services.first['id'];
          }
          
          _vehicles = vehiclesList;
          if (_vehicles.isNotEmpty) {
            _selectedVehicleId = _vehicles.first['id'];
          }

          if (_isRescheduling) {
            final resService = widget.rescheduleBooking!['serviceName'];
            final resVehicle = widget.rescheduleBooking!['vehicleName'];
            final resDateStr = widget.rescheduleBooking!['bookingDate'];
            
            if (resDateStr != null) {
              DateTime? bDate;
              if (resDateStr is Timestamp) {
                bDate = resDateStr.toDate();
              } else {
                bDate = DateTime.tryParse(resDateStr.toString());
              }
              if (bDate != null) {
                _selectedDate = bDate;
              }
            }

            try {
              _selectedServiceId = _services.firstWhere((s) => s['serviceName'] == resService)['id'];
            } catch (_) {}
            try {
              _selectedVehicleId = _vehicles.firstWhere((v) => v['vehicleName'] == resVehicle)['id'];
            } catch (_) {}
          }
          
          _isLoading = false;
        });
      }
    } else {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return DashboardLayout(
      currentRoute: '/book',
      child: Scaffold(
        backgroundColor: const Color(0xFFF8FAFC),
        body: _isLoading 
            ? const Center(child: CircularProgressIndicator(color: Color(0xFF38BDF8)))
            : Column(
                children: [
                  Expanded(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.all(16.0),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              if (_isRescheduling)
                                IconButton(
                                  icon: const Icon(Icons.arrow_back, color: Color(0xFF0F172A)),
                                  onPressed: () {
                                    if (Navigator.canPop(context)) {
                                      Navigator.pop(context);
                                    } else {
                                      Navigator.pushReplacement(context, MaterialPageRoute(builder: (context) => const DashboardScreen()));
                                    }
                                  },
                                ),
                              Text(_isRescheduling ? "Reschedule" : "Book a Wash", style: GoogleFonts.inter(color: const Color(0xFF0F172A), fontSize: 24, fontWeight: FontWeight.bold)),
                            ],
                          ),
                          const SizedBox(height: 24),
                          _buildVehicleSelector(),
                          const SizedBox(height: 24),
                          _buildServiceSelector(),
                          const SizedBox(height: 24),
                        _buildDateSelector(),
                        const SizedBox(height: 24),
                        _buildTimeSlots(),
                        const SizedBox(height: 32),
                      ],
                    ),
                  ),
                ),
                _buildStickyBottomBar(),
              ],
            ),
      ),
    );
  }

  Widget _buildVehicleSelector() {
    final isDesktop = MediaQuery.of(context).size.width >= 768;
    final cardWidth = isDesktop ? 220.0 : 140.0;
    final imageHeight = isDesktop ? 140.0 : 80.0;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text("Select Vehicle", style: GoogleFonts.inter(fontSize: 16, fontWeight: FontWeight.bold, color: const Color(0xFF0F172A))),
            GestureDetector(
              onTap: () {},
              child: Text("+ ADD NEW", style: GoogleFonts.inter(fontSize: 12, fontWeight: FontWeight.bold, color: const Color(0xFF0284C7))),
            ),
          ],
        ),
        const SizedBox(height: 12),
        if (_vehicles.isEmpty)
          const Text("No vehicles found. Please add a vehicle first.", style: TextStyle(color: Colors.red))
        else
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: _vehicles.map((v) {
                final isSelected = _selectedVehicleId == v['id'];
                return GestureDetector(
                  onTap: _isRescheduling ? null : () => setState(() => _selectedVehicleId = v['id']),
                  child: Container(
                    width: cardWidth,
                    margin: const EdgeInsets.only(right: 12),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: isSelected ? const Color(0xFF0E7490) : const Color(0xFFE2E8F0), width: isSelected ? 2 : 1),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          height: imageHeight,
                          decoration: BoxDecoration(
                            color: const Color(0xFFF1F5F9),
                            borderRadius: const BorderRadius.vertical(top: Radius.circular(10)),
                            image: v['photoUrl'] != null && _getVehicleImage(v['photoUrl']) != null
                                ? DecorationImage(image: _getVehicleImage(v['photoUrl'])!, fit: BoxFit.cover)
                                : const DecorationImage(
                                    image: NetworkImage('https://images.unsplash.com/photo-1550355291-bbee04a92027?auto=format&fit=crop&q=80'),
                                    fit: BoxFit.cover,
                                  ),
                          ),
                        ),
                        Padding(
                          padding: const EdgeInsets.all(12),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(v['vehicleName'] ?? 'Vehicle', style: GoogleFonts.inter(fontSize: 14, fontWeight: FontWeight.bold, color: const Color(0xFF0F172A)), maxLines: 1, overflow: TextOverflow.ellipsis),
                              const SizedBox(height: 2),
                              Text("${v['make']} • ${v['color']}", style: GoogleFonts.inter(fontSize: 10, color: const Color(0xFF64748B)), maxLines: 1, overflow: TextOverflow.ellipsis),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              }).toList(),
            ),
          ),
      ],
    );
  }

  Widget _buildServiceSelector() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text("Service Package", style: GoogleFonts.inter(fontSize: 16, fontWeight: FontWeight.bold, color: const Color(0xFF0F172A))),
        const SizedBox(height: 12),
        if (_services.isEmpty)
          const Text("No services available at this time.", style: TextStyle(color: Color(0xFF64748B)))
        else
          Column(
            children: _services.map((service) {
              final isSelected = _selectedServiceId == service['id'];
              final price = "\$${(service['price'] ?? 0).toStringAsFixed(2)}";
              final title = service['serviceName'] ?? 'Service';
              final desc = service['description'] ?? 'No description available.';
              final isRecommended = title.toLowerCase().contains("ceramic"); // Mock logic for recommended badge
              
              return GestureDetector(
                onTap: _isRescheduling ? null : () => setState(() => _selectedServiceId = service['id']),
                child: Container(
                  margin: const EdgeInsets.only(bottom: 12),
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: isSelected ? const Color(0xFF0E7490) : const Color(0xFFE2E8F0), width: isSelected ? 2 : 1),
                  ),
                  child: Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: isSelected ? const Color(0xFF38BDF8) : const Color(0xFFF1F5F9),
                          shape: BoxShape.circle,
                        ),
                        child: Icon(Icons.local_car_wash, color: isSelected ? Colors.white : const Color(0xFF0E7490), size: 20),
                      ),
                      const SizedBox(width: 16),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Flexible(child: Text(title, style: GoogleFonts.inter(fontSize: 15, fontWeight: FontWeight.bold, color: const Color(0xFF0F172A)), maxLines: 1, overflow: TextOverflow.ellipsis)),
                                if (isRecommended) ...[
                                  const SizedBox(width: 8),
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                    decoration: BoxDecoration(color: const Color(0xFF0E7490), borderRadius: BorderRadius.circular(10)),
                                    child: Text("RECOMMENDED", style: GoogleFonts.inter(fontSize: 8, fontWeight: FontWeight.bold, color: Colors.white)),
                                  ),
                                ],
                              ],
                            ),
                            const SizedBox(height: 4),
                            Text(desc, style: GoogleFonts.inter(fontSize: 12, color: const Color(0xFF64748B)), maxLines: 1, overflow: TextOverflow.ellipsis),
                          ],
                        ),
                      ),
                      Text(price, style: GoogleFonts.inter(fontSize: 14, fontWeight: FontWeight.bold, color: const Color(0xFF0F172A))),
                    ],
                  ),
                ),
              );
            }).toList(),
          ),
      ],
    );
  }

  Widget _buildDateSelector() {
    final now = DateTime.now();
    List<DateTime> dates = _isRescheduling ? [_selectedDate] : List.generate(14, (i) => now.add(Duration(days: i)));
    
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text("Pick Date & Time", style: GoogleFonts.inter(fontSize: 16, fontWeight: FontWeight.bold, color: const Color(0xFF0F172A))),
            Row(
              children: [
                const Icon(Icons.calendar_month, size: 14, color: Color(0xFF64748B)),
                const SizedBox(width: 4),
                Text("OCT 2023", style: GoogleFonts.inter(fontSize: 12, fontWeight: FontWeight.bold, color: const Color(0xFF64748B), letterSpacing: 1.0)),
              ],
            ),
          ],
        ),
        const SizedBox(height: 12),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: dates.map((date) {
              final isSelected = date.day == _selectedDate.day && date.month == _selectedDate.month;
              const days = ["SUN", "MON", "TUE", "WED", "THU", "FRI", "SAT"];
              final dayStr = days[date.weekday % 7];
              
              return GestureDetector(
                onTap: _isRescheduling ? null : () => setState(() => _selectedDate = date),
                child: Container(
                  width: 60,
                  margin: const EdgeInsets.only(right: 12),
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  decoration: BoxDecoration(
                    color: isSelected ? const Color(0xFF5EEAD4) : Colors.white,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: isSelected ? const Color(0xFF5EEAD4) : const Color(0xFFE2E8F0)),
                  ),
                  child: Column(
                    children: [
                      Text(dayStr, style: GoogleFonts.inter(fontSize: 10, fontWeight: FontWeight.bold, color: isSelected ? const Color(0xFF0F172A) : const Color(0xFF94A3B8))),
                      const SizedBox(height: 4),
                      Text(date.day.toString(), style: GoogleFonts.inter(fontSize: 18, fontWeight: FontWeight.bold, color: const Color(0xFF0F172A))),
                    ],
                  ),
                ),
              );
            }).toList(),
          ),
        ),
      ],
    );
  }

  Widget _buildTimeSlots() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text("MORNING SLOTS", style: GoogleFonts.inter(fontSize: 10, fontWeight: FontWeight.bold, color: const Color(0xFF64748B), letterSpacing: 1.0)),
        const SizedBox(height: 12),
        Wrap(
          spacing: 12,
          runSpacing: 12,
          children: [
            _buildTimePill("08:00 AM", _isSlotPast("08:00 AM")),
            _buildTimePill("09:30 AM", _isSlotPast("09:30 AM")),
            _buildTimePill("11:00 AM", _isSlotPast("11:00 AM")),
          ],
        ),
        const SizedBox(height: 24),
        Text("AFTERNOON SLOTS", style: GoogleFonts.inter(fontSize: 10, fontWeight: FontWeight.bold, color: const Color(0xFF64748B), letterSpacing: 1.0)),
        const SizedBox(height: 12),
        Wrap(
          spacing: 12,
          runSpacing: 12,
          children: [
            _buildTimePill("01:30 PM", _isSlotPast("01:30 PM")),
            _buildTimePill("03:00 PM", _isSlotPast("03:00 PM")),
            _buildTimePill("04:30 PM", _isSlotPast("04:30 PM")),
          ],
        ),
      ],
    );
  }
  
  Widget _buildTimePill(String time, bool isDisabled) {
    final isSelected = _selectedTime == time && !isDisabled; // Match full string
    
    return GestureDetector(
      onTap: isDisabled ? null : () => setState(() => _selectedTime = time),
      child: Container(
        width: MediaQuery.of(context).size.width / 3.5, // Make them fit nicely 3 in a row
        padding: const EdgeInsets.symmetric(vertical: 12),
        decoration: BoxDecoration(
          color: isSelected ? const Color(0xFF5EEAD4) : (isDisabled ? const Color(0xFFF8FAFC) : Colors.white),
          borderRadius: BorderRadius.circular(4),
          border: Border.all(color: isSelected ? const Color(0xFF5EEAD4) : (isDisabled ? const Color(0xFFF1F5F9) : const Color(0xFFE2E8F0))),
        ),
        child: Center(
          child: Text(
            time,
            style: GoogleFonts.inter(
              fontSize: 12,
              fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
              color: isDisabled ? const Color(0xFFCBD5E1) : const Color(0xFF0F172A),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildStickyBottomBar() {
    String totalAmount = "\$0.00";
    if (_isRescheduling) {
      totalAmount = "\$${(widget.rescheduleBooking!['totalAmount'] ?? 0).toStringAsFixed(2)}";
    } else {
      if (_services.isNotEmpty && _selectedServiceId != null) {
        final activeService = _services.firstWhere((s) => s['id'] == _selectedServiceId, orElse: () => _services.first);
        totalAmount = "\$${(activeService['price'] ?? 0).toStringAsFixed(2)}";
      }
    }

    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: Colors.white,
        border: const Border(top: BorderSide(color: Color(0xFFE2E8F0))),
        boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.05), blurRadius: 10, offset: const Offset(0, -5))],
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text("TOTAL AMOUNT", style: GoogleFonts.inter(fontSize: 10, fontWeight: FontWeight.bold, color: const Color(0xFF64748B), letterSpacing: 1.0)),
              const SizedBox(height: 2),
              Text(totalAmount, style: GoogleFonts.inter(fontSize: 24, fontWeight: FontWeight.w800, color: const Color(0xFF0F172A))),
            ],
          ),
          ElevatedButton(
            onPressed: (_vehicles.isEmpty || _isCheckingAvailability)
                ? null
                : () async {
                    if (_isSlotPast(_selectedTime)) {
                      _showError(
                        'This time slot has already passed. Please select a time at least 30 minutes from now.',
                        isWarning: true,
                      );
                      return;
                    }
                    if (!_isRescheduling && !_validateBooking()) return;

                    setState(() => _isCheckingAvailability = true);
                    final preCheckError = await _runPreBookingChecks();
                    if (preCheckError != null) {
                      if (mounted) {
                        setState(() => _isCheckingAvailability = false);
                        _showError(preCheckError);
                      }
                      return;
                    }

                    if (_isRescheduling) {
                      final error = await _confirmReschedule();
                      if (mounted) setState(() => _isCheckingAvailability = false);
                      if (error != null) {
                        if (mounted) _showError(error);
                        return;
                      }
                      if (mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text("Booking successfully rescheduled.")),
                        );
                        Navigator.pushReplacement(
                          context,
                          MaterialPageRoute(builder: (context) => const DashboardScreen()),
                        );
                      }
                      return;
                    }

                    if (mounted) setState(() => _isCheckingAvailability = false);
                    final activeService = _services.firstWhere(
                        (s) => s['id'] == _selectedServiceId,
                        orElse: () => _services.first);
                    final vehicle = _vehicles
                        .firstWhere((v) => v['id'] == _selectedVehicleId);
                    if (!mounted) return;
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (context) => CheckoutScreen(
                          service: activeService,
                          vehicle: vehicle,
                          date:
                              "${_selectedDate.year}-${_selectedDate.month.toString().padLeft(2, '0')}-${_selectedDate.day.toString().padLeft(2, '0')}, $_selectedTime",
                          bookingDateTime: _buildSelectedDateTime(),
                        ),
                      ),
                    );
                  },
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.black, // Dark black button
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
            ),
            child: _isCheckingAvailability
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                  )
                : Row(
                    children: [
                      Text(_isRescheduling ? "Reschedule" : "Pay & Book", style: GoogleFonts.inter(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold)),
                      const SizedBox(width: 8),
                      const Icon(Icons.arrow_forward, color: Colors.white, size: 18),
                    ],
                  ),
          ),
        ],
      ),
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
}
