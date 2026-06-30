import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:image_picker/image_picker.dart';
import '../../widgets/moderator_layout.dart';

class ModeratorSettingsScreen extends StatefulWidget {
  const ModeratorSettingsScreen({super.key});

  @override
  State<ModeratorSettingsScreen> createState() => _ModeratorSettingsScreenState();
}

class _ModeratorSettingsScreenState extends State<ModeratorSettingsScreen> {
  final FirebaseFirestore _db = FirebaseFirestore.instance;
  final FirebaseAuth _auth = FirebaseAuth.instance;

  String? _modName = "Moderator User";
  String? _modEmail = "";
  String? _modPhone = "";
  String? _profileImageUrl;
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _fetchModData();
  }

  Future<void> _fetchModData() async {
    final user = _auth.currentUser;
    if (user != null) {
      final doc = await _db.collection('users').doc(user.uid).get();
      if (doc.exists && mounted) {
        final data = doc.data()!;
        setState(() {
          _modName = data['name'] ?? data['fullName'] ?? "Moderator User";
          _modEmail = data['email'] ?? user.email;
          _modPhone = data['phone'] ?? data['phoneNumber'] ?? "";
          _profileImageUrl = data['profileImageUrl'];
          _isLoading = false;
        });
      }
    } else {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _updateModProfile() async {
    final user = _auth.currentUser;
    if (user != null) {
      try {
        await _db.collection('users').doc(user.uid).update({
          'name': _modName,
          'fullName': _modName,
          'phone': _modPhone,
          'phoneNumber': _modPhone,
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
        
        await _updateModProfile();
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text("Error processing image: $e"), backgroundColor: Colors.red));
        }
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return const ModeratorLayout(
        currentRoute: '/mod/settings',
        child: Center(child: CircularProgressIndicator()),
      );
    }

    return ModeratorLayout(
      currentRoute: '/mod/settings',
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(32),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text("Moderator Profile Settings", style: TextStyle(fontSize: 26, fontWeight: FontWeight.bold, color: Color(0xFF0F172A))),
            const SizedBox(height: 8),
            const Text("Manage your personal information and platform display.", style: TextStyle(fontSize: 13, color: Color(0xFF64748B))),
            const SizedBox(height: 32),
            Container(
              padding: const EdgeInsets.all(32),
              decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(8), border: Border.all(color: const Color(0xFFE2E8F0))),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      CircleAvatar(
                        radius: 48,
                        backgroundColor: const Color(0xFFE2E8F0),
                        backgroundImage: _profileImageUrl != null && _profileImageUrl!.isNotEmpty ? NetworkImage(_profileImageUrl!) : null,
                        child: _profileImageUrl == null || _profileImageUrl!.isEmpty ? const Icon(Icons.person, size: 48, color: Color(0xFF94A3B8)) : null,
                      ),
                      const SizedBox(width: 32),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text("Profile Photo", style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: Color(0xFF0F172A))),
                          const SizedBox(height: 4),
                          const Text("This will be displayed on your moderator account.", style: TextStyle(fontSize: 12, color: Color(0xFF64748B))),
                          const SizedBox(height: 12),
                          OutlinedButton.icon(
                            onPressed: _pickAndUploadImage,
                            icon: const Icon(Icons.upload, size: 16),
                            label: const Text("Upload New Photo"),
                            style: OutlinedButton.styleFrom(
                              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
                            ),
                          )
                        ],
                      )
                    ],
                  ),
                  const SizedBox(height: 32),
                  const Divider(color: Color(0xFFE2E8F0)),
                  const SizedBox(height: 32),
                  Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text("Full Name", style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Color(0xFF334155))),
                            const SizedBox(height: 8),
                            TextFormField(
                              initialValue: _modName,
                              decoration: const InputDecoration(border: OutlineInputBorder(), contentPadding: EdgeInsets.symmetric(horizontal: 16, vertical: 14)),
                              onChanged: (val) => _modName = val,
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 24),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text("Phone Number", style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Color(0xFF334155))),
                            const SizedBox(height: 8),
                            TextFormField(
                              initialValue: _modPhone,
                              decoration: const InputDecoration(border: OutlineInputBorder(), contentPadding: EdgeInsets.symmetric(horizontal: 16, vertical: 14)),
                              onChanged: (val) => _modPhone = val,
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 24),
                  Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text("Email Address (Read-Only)", style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Color(0xFF334155))),
                            const SizedBox(height: 8),
                            TextFormField(
                              initialValue: _modEmail,
                              readOnly: true,
                              style: const TextStyle(color: Color(0xFF64748B)),
                              decoration: const InputDecoration(
                                border: OutlineInputBorder(), 
                                contentPadding: EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                                filled: true,
                                fillColor: Color(0xFFF8FAFC),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 24),
                      const Expanded(child: SizedBox()), // empty
                    ],
                  ),
                  const SizedBox(height: 32),
                  const Divider(color: Color(0xFFE2E8F0)),
                  const SizedBox(height: 32),
                  const Text("Security & Authentication", style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Color(0xFF0F172A))),
                  const SizedBox(height: 8),
                  const Text("If you need to change your password or update your security credentials, please contact your system administrator.", style: TextStyle(fontSize: 13, color: Color(0xFF64748B))),
                  const SizedBox(height: 16),
                  OutlinedButton.icon(
                    onPressed: () {
                      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Please contact your Admin to change your password.")));
                    },
                    icon: const Icon(Icons.lock_outline, size: 16, color: Color(0xFF0F172A)),
                    label: const Text("Change Password", style: TextStyle(color: Color(0xFF0F172A), fontWeight: FontWeight.bold)),
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
                      side: const BorderSide(color: Color(0xFF0F172A)),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
                    ),
                  ),
                  const SizedBox(height: 32),
                  ElevatedButton(
                    onPressed: _updateModProfile,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF6366F1), 
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
                    ),
                    child: const Text("SAVE CHANGES", style: TextStyle(fontWeight: FontWeight.bold, letterSpacing: 0.5)),
                  ),
                ],
              ),
            )
          ],
        ),
      ),
    );
  }
}
