import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:image_picker/image_picker.dart';
import 'dart:convert';
import 'dart:typed_data';
import '../../widgets/dashboard_layout.dart';
import '../../widgets/top_profile_bar.dart';

class UserSettingsScreen extends StatefulWidget {
  const UserSettingsScreen({super.key});

  @override
  State<UserSettingsScreen> createState() => _UserSettingsScreenState();
}

class _UserSettingsScreenState extends State<UserSettingsScreen> {
  final FirebaseFirestore _db = FirebaseFirestore.instance;
  final FirebaseAuth _auth = FirebaseAuth.instance;

  final _nameController = TextEditingController();
  final _phoneController = TextEditingController();
  final _emailController = TextEditingController();

  String? _userAvatarUrl;

  bool _isLoading = true;
  bool _isSaving = false;

  final Map<String, bool> _connectedAccounts = {
    'Google': false,
    'Apple': false,
    'Microsoft': false,
  };

  @override
  void initState() {
    super.initState();
    _fetchUserData();
  }

  Future<void> _fetchUserData() async {
    final user = _auth.currentUser;
    if (user != null) {
      final doc = await _db.collection('users').doc(user.uid).get();
      if (doc.exists && mounted) {
        final data = doc.data()!;
        _nameController.text = data['fullName'] ?? '';
        _phoneController.text = data['phoneNumber'] ?? '';
        _emailController.text = user.email ?? data['email'] ?? '';
        _userAvatarUrl = data['photoUrl'] ?? data['profileImageUrl'];
      }
      
      final providers = user.providerData.map((e) => e.providerId).toList();
      _connectedAccounts['Google'] = providers.contains('google.com');
      _connectedAccounts['Apple'] = providers.contains('apple.com');
      _connectedAccounts['Microsoft'] = providers.contains('microsoft.com');
    }
    if (mounted) setState(() => _isLoading = false);
  }

  Future<void> _saveSettings() async {
    final user = _auth.currentUser;
    if (user == null) return;
    
    setState(() => _isSaving = true);
    try {
      await _db.collection('users').doc(user.uid).set({
        'fullName': _nameController.text.trim(),
        'phoneNumber': _phoneController.text.trim(),
        if (_userAvatarUrl != null) 'photoUrl': _userAvatarUrl,
      }, SetOptions(merge: true));

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text("Profile updated successfully", style: TextStyle(color: Colors.white)), backgroundColor: Color(0xFF16A34A)),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text("Error: $e"), backgroundColor: Colors.red),
        );
      }
    }
    if (mounted) setState(() => _isSaving = false);
  }

  Future<void> _pickAndUploadAvatar() async {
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
      } catch (e) {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text("Error: $e")));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return DashboardLayout(
      currentRoute: '/settings',
      child: Scaffold(
        backgroundColor: Colors.white,
        body: _isLoading 
          ? const Center(child: CircularProgressIndicator())
          : SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text("Account Settings", style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold, color: Color(0xFF0F172A))),
                  const SizedBox(height: 24),
                  const Text("Profile Information", style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Color(0xFF0F172A))),
                  const SizedBox(height: 16),
                  Wrap(
                    crossAxisAlignment: WrapCrossAlignment.start,
                    spacing: 32,
                    runSpacing: 32,
                    children: [
                      Center(
                        child: Column(
                          children: [
                            CircleAvatar(
                              radius: 40,
                              backgroundColor: const Color(0xFFF1F5F9),
                              backgroundImage: _userAvatarUrl != null && _userAvatarUrl!.isNotEmpty 
                                  ? (_userAvatarUrl!.startsWith('data:') 
                                      ? MemoryImage(base64Decode(_userAvatarUrl!.split(',').last)) as ImageProvider
                                      : NetworkImage(_userAvatarUrl!))
                                  : null,
                              child: _userAvatarUrl == null || _userAvatarUrl!.isEmpty ? const Icon(Icons.person, size: 40, color: Color(0xFF94A3B8)) : null,
                            ),
                            const SizedBox(height: 12),
                            TextButton.icon(
                              onPressed: _pickAndUploadAvatar,
                              icon: const Icon(Icons.upload_file, size: 16),
                              label: const Text("Upload Photo", style: TextStyle(fontSize: 12)),
                              style: TextButton.styleFrom(
                                foregroundColor: const Color(0xFF0E7490),
                              ),
                            )
                          ],
                        ),
                      ),
                      Container(
                        constraints: const BoxConstraints(minWidth: 250),
                        width: MediaQuery.of(context).size.width > 500 ? 400 : double.infinity,
                        child: Column(
                          children: [
                            _buildTextField("Full Name", _nameController),
                            const SizedBox(height: 16),
                            _buildTextField("Email Address", _emailController, readOnly: true),
                            const SizedBox(height: 16),
                            _buildTextField("Phone Number", _phoneController),
                          ],
                        ),
                      )
                    ],
                  ),
                  const SizedBox(height: 40),
                  SizedBox(
                    width: 200,
                    child: ElevatedButton(
                      onPressed: _isSaving ? null : _saveSettings,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF0E7490),
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 16),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
                      ),
                      child: _isSaving ? const SizedBox(height: 20, width: 20, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2)) : const Text("Save Changes", style: TextStyle(fontWeight: FontWeight.bold)),
                    ),
                  ),
                  const SizedBox(height: 48),
                  const Divider(height: 1, color: Color(0xFFE2E8F0)),
                  const SizedBox(height: 48),
                  const Text("Security", style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: Color(0xFF0F172A))),
                  const SizedBox(height: 8),
                  const Text("Manage your account security and password.", style: TextStyle(fontSize: 14, color: Color(0xFF64748B))),
                  const SizedBox(height: 24),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: OutlinedButton(
                      onPressed: () => _changePassword(context),
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
                        side: const BorderSide(color: Color(0xFF0F172A)),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
                      ),
                      child: const Text("Change Password", style: TextStyle(color: Color(0xFF0F172A), fontWeight: FontWeight.bold)),
                    ),
                  ),
                  const SizedBox(height: 48),
                  const Divider(height: 1, color: Color(0xFFE2E8F0)),
                  const SizedBox(height: 48),
                  const Text("Connected Accounts", style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: Color(0xFF0F172A))),
                  const SizedBox(height: 8),
                  const Text("Sign in faster by linking your social accounts.", style: TextStyle(fontSize: 14, color: Color(0xFF64748B))),
                  const SizedBox(height: 24),
                  _buildConnectedAccountRow("Google", Icons.g_mobiledata),
                  const SizedBox(height: 16),
                  _buildConnectedAccountRow("Apple", Icons.apple),
                  const SizedBox(height: 16),
                  _buildConnectedAccountRow("Microsoft", Icons.window),
                ],
              ),
            ),
      ),
    );
  }

  Widget _buildConnectedAccountRow(String provider, IconData icon) {
    final bool isConnected = _connectedAccounts[provider] ?? false;
    
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: const Color(0xFFF1F5F9),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Icon(icon, size: 24, color: const Color(0xFF0F172A)),
              ),
              const SizedBox(width: 16),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(provider, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Color(0xFF0F172A))),
                  const SizedBox(height: 4),
                  Text(isConnected ? "Connected" : "Not connected", style: TextStyle(fontSize: 12, color: isConnected ? const Color(0xFF16A34A) : const Color(0xFF64748B))),
                ],
              ),
            ],
          ),
          OutlinedButton(
            onPressed: () async {
              final user = _auth.currentUser;
              if (user == null) return;

              String providerId = '';
              if (provider == 'Google') providerId = 'google.com';
              if (provider == 'Apple') providerId = 'apple.com';
              if (provider == 'Microsoft') providerId = 'microsoft.com';

              if (isConnected) {
                try {
                  await user.unlink(providerId);
                  setState(() => _connectedAccounts[provider] = false);
                  if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text("$provider account disconnected.")));
                } catch (e) {
                  if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text("Failed to disconnect $provider: $e"), backgroundColor: Colors.red));
                }
              } else {
                try {
                  AuthProvider authProvider;
                  if (provider == 'Google') {
                    authProvider = GoogleAuthProvider();
                  } else if (provider == 'Apple') {
                    authProvider = OAuthProvider('apple.com');
                  } else {
                    authProvider = OAuthProvider('microsoft.com');
                  }
                  
                  final userCredential = await user.linkWithPopup(authProvider);
                  
                  if (userCredential.user != null && mounted) {
                    setState(() => _connectedAccounts[provider] = true);
                    
                    // Trigger welcome email via Firebase Extension
                    await _db.collection('mail').add({
                      'to': userCredential.user?.email ?? user.email,
                      'message': {
                        'subject': 'Welcome to Smart Car Wash!',
                        'text': 'You have successfully connected your $provider account.',
                        'html': '<p>You have successfully connected your <strong>$provider</strong> account to your profile!</p>'
                      }
                    });

                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text("$provider account connected successfully! Welcome email triggered.", style: const TextStyle(color: Colors.white)), backgroundColor: const Color(0xFF16A34A))
                    );
                  }
                } catch (e) {
                  if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text("Failed to connect $provider: $e"), backgroundColor: Colors.red));
                }
              }
            },
            style: OutlinedButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
              side: BorderSide(color: isConnected ? const Color(0xFFEF4444) : const Color(0xFFE2E8F0)),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
            ),
            child: Text(
              isConnected ? "Disconnect" : "Connect",
              style: TextStyle(fontWeight: FontWeight.bold, color: isConnected ? const Color(0xFFEF4444) : const Color(0xFF0F172A)),
            ),
          )
        ],
      ),
    );
  }

  Widget _buildTextField(String label, TextEditingController controller, {bool readOnly = false}) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Color(0xFF475569))),
        const SizedBox(height: 8),
        TextField(
          controller: controller,
          readOnly: readOnly,
          decoration: InputDecoration(
            filled: true,
            fillColor: readOnly ? const Color(0xFFF8FAFC) : Colors.white,
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(6), borderSide: const BorderSide(color: Color(0xFFE2E8F0))),
            enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(6), borderSide: const BorderSide(color: Color(0xFFE2E8F0))),
          ),
        ),
      ],
    );
  }

  Future<void> _changePassword(BuildContext context) async {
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
              TextField(
                controller: currentPass, 
                obscureText: true, 
                decoration: const InputDecoration(labelText: "Current Password", border: OutlineInputBorder())
              ),
              const SizedBox(height: 16),
              TextField(
                controller: newPass, 
                obscureText: true, 
                decoration: const InputDecoration(labelText: "New Password", border: OutlineInputBorder())
              ),
              const SizedBox(height: 16),
              TextField(
                controller: confirmPass, 
                obscureText: true, 
                decoration: const InputDecoration(labelText: "Confirm New Password", border: OutlineInputBorder())
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context), 
              child: const Text("Cancel", style: TextStyle(color: Color(0xFF64748B)))
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF0F172A),
                foregroundColor: Colors.white,
              ),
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
  }
}
