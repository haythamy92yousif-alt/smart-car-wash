import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

class TopProfileBar extends StatefulWidget {
  const TopProfileBar({super.key});

  @override
  State<TopProfileBar> createState() => _TopProfileBarState();
}

class _TopProfileBarState extends State<TopProfileBar> {
  final FirebaseAuth _auth = FirebaseAuth.instance;
  final FirebaseFirestore _db = FirebaseFirestore.instance;
  String? _avatarUrl;

  @override
  void initState() {
    super.initState();
    _fetchAvatar();
  }

  Future<void> _fetchAvatar() async {
    final user = _auth.currentUser;
    if (user != null) {
      final doc = await _db.collection('users').doc(user.uid).get();
      if (doc.exists && mounted) {
        setState(() {
          _avatarUrl = doc.data()?['photoUrl'] ?? doc.data()?['profileImageUrl'];
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        IconButton(
          icon: const Icon(Icons.notifications_none, color: Color(0xFF0F172A)),
          onPressed: () {},
        ),
        const SizedBox(width: 8),
        CircleAvatar(
          radius: 16,
          backgroundColor: const Color(0xFFE2E8F0),
          backgroundImage: _avatarUrl != null && _avatarUrl!.isNotEmpty 
              ? (_avatarUrl!.startsWith('data:') 
                  ? MemoryImage(base64Decode(_avatarUrl!.split(',').last)) as ImageProvider
                  : NetworkImage(_avatarUrl!))
              : null,
          child: _avatarUrl == null || _avatarUrl!.isEmpty
              ? const Icon(Icons.person, color: Color(0xFF94A3B8), size: 20)
              : null,
        ),
        const SizedBox(width: 24),
      ],
    );
  }
}
