import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../../widgets/dashboard_layout.dart';
import '../../widgets/top_profile_bar.dart';

class SupportScreen extends StatefulWidget {
  const SupportScreen({super.key});

  @override
  State<SupportScreen> createState() => _SupportScreenState();
}

class _SupportScreenState extends State<SupportScreen> {

  @override
  Widget build(BuildContext context) {
    return DashboardLayout(
      currentRoute: '/support',
      child: Scaffold(
        backgroundColor: const Color(0xFFF8FAFC),
        appBar: AppBar(
          backgroundColor: const Color(0xFFF8FAFC),
          elevation: 0,
          title: const Text("Support & Help Center", style: TextStyle(color: Color(0xFF0F172A), fontWeight: FontWeight.bold)),
          actions: const [TopProfileBar()],
        ),
        body: SingleChildScrollView(
          padding: const EdgeInsets.all(16.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                "How can we help you today?",
                style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold, color: Color(0xFF0F172A)),
              ),
              const SizedBox(height: 8),
              const Text(
                "Find answers or contact our support team below.",
                style: TextStyle(fontSize: 14, color: Color(0xFF64748B)),
              ),
              const SizedBox(height: 48),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    flex: 2,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _buildContactCard(
                          icon: Icons.star_outline,
                          title: "System Feedback",
                          description: "Rate your overall experience with our app.",
                          actionText: "Rate App",
                          onTap: () {
                            _showAppRatingDialog(context);
                          },
                        ),
                        const SizedBox(height: 24),
                        _buildContactCard(
                          icon: Icons.email_outlined,
                          title: "Email Support",
                          description: "Send us an email and we'll get back to you within 24 hours.",
                          actionText: "Send Email",
                          onTap: () {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(content: Text("Opening default email client... (support@smartcarwash.com)")),
                            );
                          },
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 48),
                  Expanded(
                    flex: 3,
                    child: Container(
                      padding: const EdgeInsets.all(32),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: const Color(0xFFE2E8F0)),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text("Frequently Asked Questions", style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Color(0xFF0F172A))),
                          const SizedBox(height: 24),
                          _buildFaqItem("How do I cancel my booking?", "You can cancel or reschedule your booking by visiting the Dashboard and clicking 'RESCHEDULE' or navigating to your My Vehicles history."),
                          const Divider(height: 32, color: Color(0xFFE2E8F0)),
                          _buildFaqItem("What happens if it rains?", "We offer a 48-hour rain guarantee. If it rains within 48 hours of your wash, bring your car back for a free exterior rinse."),
                          const Divider(height: 32, color: Color(0xFFE2E8F0)),
                          _buildFaqItem("Can I change my assigned Bay?", "Bays are auto-assigned based on availability and vehicle size. Speak to an attendant upon arrival if you need a specific bay."),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        floatingActionButton: FloatingActionButton.extended(
          onPressed: () {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(content: Text("Connecting to a Live Support Agent...")),
            );
          },
          backgroundColor: const Color(0xFF0284C7),
          icon: const Icon(Icons.chat_bubble_outline, color: Colors.white),
          label: const Text("Live Chat", style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
        ),
      ),
    );
  }

  Widget _buildContactCard({required IconData icon, required String title, required String description, required String actionText, required VoidCallback onTap}) {
    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(color: const Color(0xFFF0F9FF), borderRadius: BorderRadius.circular(8)),
            child: Icon(icon, color: const Color(0xFF0284C7)),
          ),
          const SizedBox(height: 16),
          Text(title, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Color(0xFF0F172A))),
          const SizedBox(height: 8),
          Text(description, style: const TextStyle(fontSize: 14, color: Color(0xFF64748B))),
          const SizedBox(height: 24),
          OutlinedButton(
            onPressed: onTap,
            style: OutlinedButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
              side: const BorderSide(color: Color(0xFFE2E8F0)),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
            ),
            child: Text(actionText, style: const TextStyle(fontWeight: FontWeight.bold, color: Color(0xFF0F172A))),
          ),
        ],
      ),
    );
  }

  Widget _buildFaqItem(String question, String answer) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(question, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: Color(0xFF0F172A))),
        const SizedBox(height: 8),
        Text(answer, style: const TextStyle(fontSize: 14, color: Color(0xFF64748B), height: 1.5)),
      ],
    );
  }

  void _showAppRatingDialog(BuildContext context) {
    // No underscore prefix on local variables (Dart convention).
    int rating = 5;
    final commentController = TextEditingController();
    bool isSubmitting = false;
    const int maxCommentLength = 500;

    showDialog(
      context: context,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              backgroundColor: Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              title: const Text("Rate the Platform",
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18)),
              content: SizedBox(
                width: 400,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      "How has your overall experience been with the Smart Car Wash app?",
                      style: TextStyle(color: Color(0xFF64748B)),
                    ),
                    const SizedBox(height: 24),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: List.generate(5, (index) {
                        return IconButton(
                          onPressed: () =>
                              setDialogState(() => rating = index + 1),
                          icon: Icon(
                            index < rating ? Icons.star : Icons.star_border,
                            color: const Color(0xFFF59E0B),
                            size: 32,
                          ),
                        );
                      }),
                    ),
                    const SizedBox(height: 24),
                    TextField(
                      controller: commentController,
                      maxLines: 3,
                      maxLength: maxCommentLength,
                      decoration: InputDecoration(
                        hintText: "Add a comment (optional)",
                        filled: true,
                        fillColor: const Color(0xFFF8FAFC),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(8),
                          borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(8),
                          borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: isSubmitting ? null : () => Navigator.pop(context),
                  child: const Text("Cancel",
                      style: TextStyle(color: Color(0xFF64748B))),
                ),
                ElevatedButton(
                  onPressed: isSubmitting
                      ? null
                      : () async {
                          // --- Validation ---
                          if (rating < 1 || rating > 5) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text('Please select a star rating.'),
                                backgroundColor: Colors.red,
                              ),
                            );
                            return;
                          }
                          final comment = commentController.text.trim();
                          if (comment.length > maxCommentLength) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text(
                                    'Comment must be $maxCommentLength characters or fewer.'),
                                backgroundColor: Colors.red,
                              ),
                            );
                            return;
                          }

                          setDialogState(() => isSubmitting = true);

                          try {
                            final auth = FirebaseAuth.instance;
                            final db   = FirebaseFirestore.instance;
                            final uid  = auth.currentUser!.uid;

                            // Spam check — one SYSTEM feedback per user.
                            final existing = await db
                                .collection('feedbacks')
                                .where('userId', isEqualTo: uid)
                                .where('bookingId', isEqualTo: 'SYSTEM')
                                .limit(1)
                                .get();
                            if (existing.docs.isNotEmpty) {
                              setDialogState(() => isSubmitting = false);
                              if (context.mounted) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(
                                    content: Text(
                                        'You have already submitted platform feedback. Thank you!'),
                                    backgroundColor: Colors.orange,
                                  ),
                                );
                              }
                              return;
                            }

                            // centerId is required by Firestore rules — use 'SYSTEM' as fallback.
                            final userDoc =
                                await db.collection('users').doc(uid).get();
                            final centerId =
                                (userDoc.data()?['centerId'] as String?)
                                    ?.isNotEmpty == true
                                    ? userDoc.data()!['centerId'] as String
                                    : 'SYSTEM';

                            await db.collection('feedbacks').add({
                              'bookingId': 'SYSTEM',
                              'centerId': centerId,
                              'userId': uid,
                              'rating': rating,
                              'comment': comment,
                              'status': 'Pending',
                              'createdAt': FieldValue.serverTimestamp(),
                            });

                            if (context.mounted) {
                              Navigator.pop(context);
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                  content: Text(
                                      'Thank you! Your feedback helps us improve.'),
                                  backgroundColor: Color(0xFF16A34A),
                                ),
                              );
                            }
                          } catch (_) {
                            setDialogState(() => isSubmitting = false);
                            if (context.mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                  content: Text(
                                      'Failed to submit feedback. Please try again.'),
                                  backgroundColor: Colors.red,
                                ),
                              );
                            }
                          }
                        },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF0284C7),
                    foregroundColor: Colors.white,
                  ),
                  child: isSubmitting
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(
                              color: Colors.white, strokeWidth: 2))
                      : const Text("Submit"),
                ),
              ],
            );
          },
        );
      },
    );
  }
}
