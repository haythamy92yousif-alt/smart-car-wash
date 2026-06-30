import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:image_picker/image_picker.dart';
import '../../widgets/admin_layout.dart';

class AdminSettingsScreen extends StatefulWidget {
  const AdminSettingsScreen({super.key});

  @override
  State<AdminSettingsScreen> createState() => _AdminSettingsScreenState();
}

class _AdminSettingsScreenState extends State<AdminSettingsScreen> {
  final FirebaseFirestore _db = FirebaseFirestore.instance;
  final FirebaseAuth _auth = FirebaseAuth.instance;
  String? _adminCenterId;
  String _baseCurrency = "\$";
  String _timezone = "UTC -8:00 Pacific Standard Time";
  String? _logoUrl;
  String? _userAvatarUrl;
  bool _isLoading = true;

  final TextEditingController _nameController = TextEditingController();
  final TextEditingController _emailController = TextEditingController();
  final TextEditingController _phoneController = TextEditingController();
  final TextEditingController _addressController = TextEditingController();
  final TextEditingController _vatController = TextEditingController();

  final List<String> _daysOfWeek = ['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'];
  Map<String, Map<String, dynamic>> _operatingHours = {};

  @override
  void initState() {
    super.initState();
    _initDefaultHours();
    _fetchAdminData();
  }

  void _initDefaultHours() {
    for (var day in _daysOfWeek) {
      _operatingHours[day] = {
        'open': '09:00 AM',
        'close': '06:00 PM',
        'isClosed': false,
      };
    }
  }

  Future<void> _fetchAdminData() async {
    try {
      final user = _auth.currentUser;
      if (user != null) {
        final doc = await _db.collection('users').doc(user.uid).get();
        if (doc.exists && mounted) {
          _adminCenterId = doc.data()?['centerId'];
          setState(() {
            _userAvatarUrl = doc.data()?['photoUrl'];
          });
          if (_adminCenterId != null) {
            await _fetchCenterSettings();
          } else {
            setState(() { _isLoading = false; });
          }
        }
      }
    } catch (e) {
      setState(() { _isLoading = false; });
    }
  }

  Future<void> _fetchCenterSettings() async {
    try {
      final doc = await _db.collection('car_wash_centers').doc(_adminCenterId).get();
      if (doc.exists && doc.data() != null) {
        final data = doc.data()!;
        _baseCurrency = data['baseCurrency'] ?? "\$";
        _logoUrl = data['logoUrl'];
        _timezone = data['timezone'] ?? "UTC -8:00 Pacific Standard Time";
        _nameController.text = data['platformDisplayName'] ?? "Smart Car Wash Center";
        _emailController.text = data['primaryEmail'] ?? "admin@smartcarwash.com";
        _phoneController.text = data['primaryPhone'] ?? "";
        _addressController.text = data['address'] ?? "";
        _vatController.text = (data['vatRate'] ?? 12.5).toString();

        if (data.containsKey('operatingHours')) {
          Map<String, dynamic> savedHours = data['operatingHours'];
          for (var day in _daysOfWeek) {
            if (savedHours.containsKey(day)) {
              _operatingHours[day] = Map<String, dynamic>.from(savedHours[day]);
            }
          }
        }
      }
      if (mounted) {
        setState(() { _isLoading = false; });
      }
    } catch (e) {
      print("Error fetching settings: $e");
      if (mounted) {
        setState(() { _isLoading = false; });
      }
    }
  }

  Future<void> _saveOperatingHours() async {
    if (_adminCenterId == null) return;
    try {
      await _db.collection('car_wash_centers').doc(_adminCenterId).set({
        'operatingHours': _operatingHours,
      }, SetOptions(merge: true));
      
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text("Operating hours saved successfully."), backgroundColor: Colors.green),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text("Error saving hours: $e"), backgroundColor: Colors.red),
        );
      }
    }
  }

  Future<void> _updateCenterField(String field, dynamic value) async {
    if (_adminCenterId == null) return;
    try {
      await _db.collection('car_wash_centers').doc(_adminCenterId).set({
        field: value,
      }, SetOptions(merge: true));
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Saved successfully.")));
      }
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text("Error: $e")));
    }
  }

  Future<void> _pickAndUploadLogo() async {
    final ImagePicker picker = ImagePicker();
    final XFile? image = await picker.pickImage(source: ImageSource.gallery);
    
    if (image != null) {
      try {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Processing logo...")));
        }
        final Uint8List data = await image.readAsBytes();
        final base64String = base64Encode(data);
        final mimeType = image.mimeType ?? 'image/png';
        final dataUri = 'data:$mimeType;base64,$base64String';
        
        setState(() => _logoUrl = dataUri);
        await _updateCenterField('logoUrl', dataUri);
      } catch (e) {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text("Error: $e")));
      }
    }
  }

  Future<void> _pickAndUploadUserAvatar() async {
    final ImagePicker picker = ImagePicker();
    final XFile? image = await picker.pickImage(source: ImageSource.gallery);
    
    if (image != null) {
      try {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Processing avatar...")));
        final Uint8List data = await image.readAsBytes();
        final base64String = base64Encode(data);
        final mimeType = image.mimeType ?? 'image/png';
        final dataUri = 'data:$mimeType;base64,$base64String';
        
        setState(() => _userAvatarUrl = dataUri);
        final user = _auth.currentUser;
        if (user != null) {
          await _db.collection('users').doc(user.uid).set({'photoUrl': dataUri}, SetOptions(merge: true));
          if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Avatar updated.")));
        }
      } catch (e) {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text("Error: $e")));
      }
    }
  }

  Future<void> _saveGeneralSettings() async {
    if (_adminCenterId == null) return;
    try {
      await _db.collection('car_wash_centers').doc(_adminCenterId).set({
        'platformDisplayName': _nameController.text,
        'primaryEmail': _emailController.text,
        'primaryPhone': _phoneController.text,
        'address': _addressController.text,
        'vatRate': double.tryParse(_vatController.text) ?? 12.5,
        'timezone': _timezone,
      }, SetOptions(merge: true));
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("General settings saved successfully."), backgroundColor: Colors.green));
      }
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text("Error: $e"), backgroundColor: Colors.red));
    }
  }

  Future<void> _selectTime(String day, bool isOpenTime) async {
    TimeOfDay initialTime = const TimeOfDay(hour: 9, minute: 0);
    
    final currentStr = isOpenTime ? _operatingHours[day]!['open'] : _operatingHours[day]!['close'];
    try {
      // Very basic parsing for demo purposes
      final parts = currentStr.split(' ');
      final timeParts = parts[0].split(':');
      int hour = int.parse(timeParts[0]);
      int min = int.parse(timeParts[1]);
      if (parts[1] == 'PM' && hour != 12) hour += 12;
      if (parts[1] == 'AM' && hour == 12) hour = 0;
      initialTime = TimeOfDay(hour: hour, minute: min);
    } catch (e) {
      // Ignore parse error, use default
    }

    final TimeOfDay? picked = await showTimePicker(
      context: context,
      initialTime: initialTime,
    );

    if (picked != null && mounted) {
      setState(() {
        final String formattedTime = picked.format(context);
        if (isOpenTime) {
          _operatingHours[day]!['open'] = formattedTime;
        } else {
          _operatingHours[day]!['close'] = formattedTime;
        }
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return AdminLayout(
      currentRoute: '/admin/settings',
      child: Column(
        children: [
          _buildTopBar(),
          Expanded(
            child: _isLoading
                ? const Center(child: CircularProgressIndicator())
                : SingleChildScrollView(
                    padding: const EdgeInsets.all(40),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          "Settings",
                          style: TextStyle(fontSize: 26, fontWeight: FontWeight.bold, color: Color(0xFF0F172A)),
                        ),
                        const SizedBox(height: 6),
                        const Text(
                          "Configure global platform parameters and enterprise-wide system logic.",
                          style: TextStyle(fontSize: 13, color: Color(0xFF64748B)),
                        ),
                        const Divider(height: 40, color: Color(0xFFE2E8F0)),
                        _buildGeneralSettingsSection(),
                        const SizedBox(height: 40),
                        _buildSecuritySection(),
                        const SizedBox(height: 40),
                        _buildOperatingHoursSection(),
                        const SizedBox(height: 40),
                        _buildFinancialSection(),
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
              child: const Row(
                children: [
                  SizedBox(width: 12),
                  Icon(Icons.search, size: 16, color: Color(0xFF94A3B8)),
                  SizedBox(width: 8),
                  Text("Global system search...", style: TextStyle(color: Color(0xFF94A3B8), fontSize: 13)),
                ],
              ),
            ),
          ),
          const SizedBox(width: 16),
          TextButton(onPressed: () {}, child: const Text("Global view", style: TextStyle(fontSize: 13, color: Color(0xFF475569)))),
          TextButton(onPressed: () {}, child: const Text("Site Metrics", style: TextStyle(fontSize: 13, color: Color(0xFF475569)))),
          const SizedBox(width: 8),
          IconButton(icon: const Icon(Icons.notifications_none, size: 20, color: Color(0xFF0F172A)), onPressed: () {}),
          IconButton(icon: const Icon(Icons.help_outline, size: 20, color: Color(0xFF0F172A)), onPressed: () {}),
          const SizedBox(width: 4),
          CircleAvatar(
            radius: 16,
            backgroundColor: const Color(0xFF0F172A),
            backgroundImage: _userAvatarUrl != null && _userAvatarUrl!.isNotEmpty ? NetworkImage(_userAvatarUrl!) : null,
            child: _userAvatarUrl == null || _userAvatarUrl!.isEmpty ? const Icon(Icons.person, color: Colors.white, size: 18) : null,
          ),
          const SizedBox(width: 8),
        ],
      ),
    );
  }

  Widget _buildGeneralSettingsSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Row(
              children: [
                Icon(Icons.tune_outlined, size: 18, color: Color(0xFF0E7490)),
                SizedBox(width: 10),
                Text("General Settings", style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Color(0xFF0F172A))),
              ],
            ),
            ElevatedButton(
              onPressed: _saveGeneralSettings,
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF0E7490),
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
                elevation: 0,
              ),
              child: const Text("SAVE CHANGES", style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, letterSpacing: 0.5)),
            ),
          ],
        ),
        const SizedBox(height: 20),
        Container(
          padding: const EdgeInsets.all(28),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: const Color(0xFFE2E8F0)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text("Center Logo", style: TextStyle(fontSize: 11, color: Color(0xFF64748B), fontWeight: FontWeight.w500)),
                        const SizedBox(height: 6),
                        Row(
                          children: [
                            CircleAvatar(
                              radius: 28,
                              backgroundColor: const Color(0xFFE2E8F0),
                              backgroundImage: _logoUrl != null && _logoUrl!.isNotEmpty ? NetworkImage(_logoUrl!) : null,
                              child: _logoUrl == null || _logoUrl!.isEmpty ? const Icon(Icons.business, size: 28, color: Color(0xFF94A3B8)) : null,
                            ),
                            const SizedBox(width: 16),
                            OutlinedButton.icon(onPressed: _pickAndUploadLogo, icon: const Icon(Icons.upload, size: 16), label: const Text("Upload Logo")),
                          ],
                        ),
                      ],
                    ),
                  ),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text("Admin Avatar", style: TextStyle(fontSize: 11, color: Color(0xFF64748B), fontWeight: FontWeight.w500)),
                        const SizedBox(height: 6),
                        Row(
                          children: [
                            CircleAvatar(
                              radius: 28,
                              backgroundColor: const Color(0xFFE2E8F0),
                              backgroundImage: _userAvatarUrl != null && _userAvatarUrl!.isNotEmpty ? NetworkImage(_userAvatarUrl!) : null,
                              child: _userAvatarUrl == null || _userAvatarUrl!.isEmpty ? const Icon(Icons.person, size: 28, color: Color(0xFF94A3B8)) : null,
                            ),
                            const SizedBox(width: 16),
                            OutlinedButton.icon(onPressed: _pickAndUploadUserAvatar, icon: const Icon(Icons.upload, size: 16), label: const Text("Upload Avatar")),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 24),
              Row(
                children: [
                  Expanded(child: _buildTextField("Platform Display Name", _nameController)),
                  const SizedBox(width: 20),
                  Expanded(child: _buildTextField("Primary Contact Email", _emailController, readOnly: true)),
                ],
              ),
              const SizedBox(height: 20),
              Row(
                children: [
                  Expanded(child: _buildTextField("Primary Phone Number", _phoneController)),
                  const SizedBox(width: 20),
                  Expanded(
                    child: _buildDropdownField("System Timezone", _timezone, [
                      "UTC -8:00 Pacific Standard Time",
                      "UTC -5:00 Eastern Standard Time",
                      "UTC +0:00 Greenwich Mean Time",
                      "UTC +8:00 China Standard Time"
                    ], (v) {
                      if (v != null) setState(() => _timezone = v);
                    }),
                  ),
                ],
              ),
              const SizedBox(height: 20),
              Row(
                children: [
                  Expanded(child: _buildTextField("Location Address", _addressController)),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildSecuritySection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Row(
          children: [
            Icon(Icons.security, size: 18, color: Color(0xFF0E7490)),
            SizedBox(width: 10),
            Text("Security", style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Color(0xFF0F172A))),
          ],
        ),
        const SizedBox(height: 20),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(28),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: const Color(0xFFE2E8F0)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text("Admin Account Password", style: TextStyle(fontWeight: FontWeight.bold, color: Color(0xFF0F172A))),
              const SizedBox(height: 8),
              const Text("Securely reset your password by receiving a link to your email.", style: TextStyle(fontSize: 12, color: Color(0xFF64748B))),
              const SizedBox(height: 16),
              OutlinedButton(
                onPressed: () {
                  final TextEditingController currentPass = TextEditingController();
                  final TextEditingController newPass = TextEditingController();
                  final TextEditingController confirmPass = TextEditingController();

                  showDialog(
                    context: context,
                    builder: (context) {
                      return AlertDialog(
                        backgroundColor: Colors.white,
                        title: const Text("Change Password", style: TextStyle(fontWeight: FontWeight.bold, color: Color(0xFF0F172A))),
                        content: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            TextField(controller: currentPass, obscureText: true, decoration: const InputDecoration(labelText: "Current Password", border: OutlineInputBorder())),
                            const SizedBox(height: 16),
                            TextField(controller: newPass, obscureText: true, decoration: const InputDecoration(labelText: "New Password", border: OutlineInputBorder())),
                            const SizedBox(height: 16),
                            TextField(controller: confirmPass, obscureText: true, decoration: const InputDecoration(labelText: "Confirm New Password", border: OutlineInputBorder())),
                          ],
                        ),
                        actions: [
                          TextButton(onPressed: () => Navigator.pop(context), child: const Text("Cancel", style: TextStyle(color: Color(0xFF64748B)))),
                          ElevatedButton(
                            style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF0F172A), foregroundColor: Colors.white),
                            onPressed: () async {
                              if (newPass.text != confirmPass.text) {
                                ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("New passwords do not match!")));
                                return;
                              }
                              if (newPass.text.length < 6) {
                                ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Password must be at least 6 characters.")));
                                return;
                              }
                              try {
                                final user = _auth.currentUser;
                                if (user != null && user.email != null) {
                                  AuthCredential credential = EmailAuthProvider.credential(email: user.email!, password: currentPass.text);
                                  await user.reauthenticateWithCredential(credential);
                                  await user.updatePassword(newPass.text);
                                  if (context.mounted) {
                                    Navigator.pop(context);
                                    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Password changed successfully!", style: TextStyle(color: Colors.white)), backgroundColor: Color(0xFF16A34A)));
                                  }
                                }
                              } catch (e) {
                                if (context.mounted) {
                                  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text("Error: ${e.toString()}"), backgroundColor: Colors.red));
                                }
                              }
                            },
                            child: const Text("Save"),
                          ),
                        ],
                      );
                    }
                  );
                },
                style: OutlinedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
                  side: const BorderSide(color: Color(0xFF0F172A)),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
                ),
                child: const Text("Change Password", style: TextStyle(color: Color(0xFF0F172A), fontWeight: FontWeight.bold, fontSize: 13)),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildOperatingHoursSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Row(
              children: [
                Icon(Icons.access_time, size: 18, color: Color(0xFF0E7490)),
                SizedBox(width: 10),
                Text("Operating Hours", style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Color(0xFF0F172A))),
              ],
            ),
            ElevatedButton(
              onPressed: _saveOperatingHours,
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF16A34A),
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
                elevation: 0,
              ),
              child: const Text("SAVE HOURS", style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, letterSpacing: 0.5)),
            ),
          ],
        ),
        const SizedBox(height: 20),
        Container(
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: const Color(0xFFE2E8F0)),
          ),
          child: Column(
            children: _daysOfWeek.map((day) {
              final isClosed = _operatingHours[day]!['isClosed'] as bool;
              final bool isLast = day == _daysOfWeek.last;
              
              return Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
                    child: Row(
                      children: [
                        SizedBox(
                          width: 120,
                          child: Text(
                            day,
                            style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: Color(0xFF0F172A)),
                          ),
                        ),
                        Switch(
                          value: !isClosed,
                          activeColor: const Color(0xFF0E7490),
                          onChanged: (val) {
                            setState(() {
                              _operatingHours[day]!['isClosed'] = !val;
                            });
                          },
                        ),
                        const SizedBox(width: 16),
                        Text(
                          !isClosed ? "Open" : "Closed",
                          style: TextStyle(
                            fontSize: 13,
                            color: !isClosed ? const Color(0xFF0E7490) : const Color(0xFF94A3B8),
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const Spacer(),
                        if (!isClosed) ...[
                          InkWell(
                            onTap: () => _selectTime(day, true),
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                              decoration: BoxDecoration(
                                color: const Color(0xFFF8FAFC),
                                borderRadius: BorderRadius.circular(4),
                                border: Border.all(color: const Color(0xFFE2E8F0)),
                              ),
                              child: Text(
                                _operatingHours[day]!['open'],
                                style: const TextStyle(fontSize: 13, color: Color(0xFF0F172A), fontWeight: FontWeight.w500),
                              ),
                            ),
                          ),
                          const Padding(
                            padding: EdgeInsets.symmetric(horizontal: 12),
                            child: Text("-", style: TextStyle(color: Color(0xFF64748B))),
                          ),
                          InkWell(
                            onTap: () => _selectTime(day, false),
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                              decoration: BoxDecoration(
                                color: const Color(0xFFF8FAFC),
                                borderRadius: BorderRadius.circular(4),
                                border: Border.all(color: const Color(0xFFE2E8F0)),
                              ),
                              child: Text(
                                _operatingHours[day]!['close'],
                                style: const TextStyle(fontSize: 13, color: Color(0xFF0F172A), fontWeight: FontWeight.w500),
                              ),
                            ),
                          ),
                        ] else ...[
                          const Padding(
                            padding: EdgeInsets.symmetric(vertical: 8),
                            child: Text("Closed all day", style: TextStyle(fontSize: 13, color: Color(0xFF94A3B8), fontStyle: FontStyle.italic)),
                          ),
                        ],
                      ],
                    ),
                  ),
                  if (!isLast) const Divider(height: 1, color: Color(0xFFE2E8F0)),
                ],
              );
            }).toList(),
          ),
        ),
      ],
    );
  }

  Widget _buildFinancialSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Row(
          children: [
            Icon(Icons.attach_money_outlined, size: 18, color: Color(0xFF0E7490)),
            SizedBox(width: 10),
            Text("Financial & Pricing", style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Color(0xFF0F172A))),
          ],
        ),
        const SizedBox(height: 20),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Container(
                padding: const EdgeInsets.all(28),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: const Color(0xFFE2E8F0)),
                ),
                child: Column(
                  children: [
                    _buildSettingRow(
                      title: "Global VAT/Tax Rate",
                      subtitle: "Applied to all point-of-sale transactions",
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          SizedBox(
                            width: 70,
                            height: 40,
                            child: TextField(
                              controller: _vatController,
                              keyboardType: const TextInputType.numberWithOptions(decimal: true),
                              textAlign: TextAlign.center,
                              style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: Color(0xFF0F172A)),
                              decoration: InputDecoration(
                                contentPadding: EdgeInsets.zero,
                                filled: true,
                                fillColor: const Color(0xFFF1F5F9),
                                border: OutlineInputBorder(borderRadius: BorderRadius.circular(4), borderSide: const BorderSide(color: Color(0xFFE2E8F0))),
                                enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(4), borderSide: const BorderSide(color: Color(0xFFE2E8F0))),
                              ),
                              onSubmitted: (v) {
                                _saveGeneralSettings();
                              },
                            ),
                          ),
                          const SizedBox(width: 8),
                          const Text("%", style: TextStyle(fontSize: 16, color: Color(0xFF64748B))),
                        ],
                      ),
                    ),
                    const Divider(color: Color(0xFFF1F5F9)),
                    _buildSettingRow(
                      title: "Base Currency",
                      subtitle: "Used for internal reporting and dashboards",
                      trailing: DropdownButtonHideUnderline(
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 0),
                          decoration: BoxDecoration(
                            color: const Color(0xFFF1F5F9),
                            borderRadius: BorderRadius.circular(4),
                            border: Border.all(color: const Color(0xFFE2E8F0)),
                          ),
                          child: DropdownButton<String>(
                            value: _baseCurrency,
                            items: const [
                              DropdownMenuItem(value: '\$', child: Text('USD (\$)', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w500))),
                              DropdownMenuItem(value: '€', child: Text('EUR (€)', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w500))),
                              DropdownMenuItem(value: '£', child: Text('GBP (£)', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w500))),
                              DropdownMenuItem(value: '¥', child: Text('JPY (¥)', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w500))),
                              DropdownMenuItem(value: 'RM', child: Text('MYR (RM)', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w500))),
                            ],
                            onChanged: (val) {
                              if (val != null) {
                                setState(() => _baseCurrency = val);
                                _updateCenterField('baseCurrency', val);
                              }
                            },
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildSettingRow({required String title, required String subtitle, required Widget trailing}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 14),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Color(0xFF0F172A))),
                const SizedBox(height: 4),
                Text(subtitle, style: const TextStyle(fontSize: 11, color: Color(0xFF64748B))),
              ],
            ),
          ),
          const SizedBox(width: 20),
          trailing,
        ],
      ),
    );
  }

  Widget _buildTextField(String label, TextEditingController controller, {bool readOnly = false}) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: const TextStyle(fontSize: 11, color: Color(0xFF64748B), fontWeight: FontWeight.w500)),
        const SizedBox(height: 6),
        TextField(
          controller: controller,
          readOnly: readOnly,
          style: TextStyle(fontSize: 13, color: readOnly ? const Color(0xFF64748B) : const Color(0xFF0F172A)),
          decoration: InputDecoration(
            filled: true,
            fillColor: readOnly ? const Color(0xFFF1F5F9) : const Color(0xFFF8FAFC),
            contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(6), borderSide: const BorderSide(color: Color(0xFFE2E8F0))),
            enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(6), borderSide: const BorderSide(color: Color(0xFFE2E8F0))),
            focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(6), borderSide: const BorderSide(color: Color(0xFF0E7490))),
          ),
        ),
      ],
    );
  }

  Widget _buildDropdownField(String label, String value, List<String> options, ValueChanged<String?> onChanged) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: const TextStyle(fontSize: 11, color: Color(0xFF64748B), fontWeight: FontWeight.w500)),
        const SizedBox(height: 6),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 0),
          decoration: BoxDecoration(
            color: const Color(0xFFF8FAFC),
            borderRadius: BorderRadius.circular(6),
            border: Border.all(color: const Color(0xFFE2E8F0)),
          ),
          child: DropdownButtonHideUnderline(
            child: DropdownButton<String>(
              isExpanded: true,
              value: value,
              items: options.map((o) => DropdownMenuItem(value: o, child: Text(o, style: const TextStyle(fontSize: 13, color: Color(0xFF0F172A))))).toList(),
              onChanged: onChanged,
            ),
          ),
        ),
      ],
    );
  }
}
