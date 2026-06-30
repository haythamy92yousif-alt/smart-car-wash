import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../../services/auth_service.dart';
import '../../models/vehicle_model.dart';
import '../../models/user_model.dart';
import '../user/dashboard_screen.dart';
import 'login_screen.dart';

class RegisterScreen extends StatefulWidget {
  const RegisterScreen({super.key});

  @override
  State<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends State<RegisterScreen> {
  final AuthService _authService = AuthService();
  final FirebaseFirestore _db = FirebaseFirestore.instance;

  final TextEditingController _nameController = TextEditingController();
  final TextEditingController _emailController = TextEditingController();
  final TextEditingController _phoneController = TextEditingController();
  final TextEditingController _passwordController = TextEditingController();

  final TextEditingController _makeController = TextEditingController();
  final TextEditingController _modelController = TextEditingController();
  final TextEditingController _plateController = TextEditingController();
  final TextEditingController _colorController = TextEditingController();

  bool _agreedToTerms = false;
  String _selectedSizeType = 'Sedan';
  bool _isLoading = false;
  bool _passwordVisible = false;
  String _password = '';

  // Password requirement checks
  bool get _hasMinLength        => _password.length >= 8;
  bool get _hasUppercase        => _password.contains(RegExp(r'[A-Z]'));
  bool get _hasLowercase        => _password.contains(RegExp(r'[a-z]'));
  bool get _hasNumber           => _password.contains(RegExp(r'[0-9]'));
  bool get _hasSpecialCharacter => _password.contains(RegExp(r'[!@#$%^&*(),.?":{}|<>]'));
  bool get _passwordValid       =>
      _hasMinLength && _hasUppercase && _hasLowercase &&
      _hasNumber && _hasSpecialCharacter;

  @override
  void initState() {
    super.initState();
    _passwordController.addListener(() {
      setState(() { _password = _passwordController.text; });
    });
  }

  @override
  void dispose() {
    _nameController.dispose();
    _emailController.dispose();
    _phoneController.dispose();
    _passwordController.dispose();
    _makeController.dispose();
    _modelController.dispose();
    _plateController.dispose();
    _colorController.dispose();
    super.dispose();
  }

  String? _validateEmail(String email) {
    if (email.isEmpty) return "Email is required.";
    final emailRegex = RegExp(r'^[\w\.\+\-]+@[\w\-]+\.[a-zA-Z]{2,}$');
    if (!emailRegex.hasMatch(email)) return "Enter a valid email address.";
    return null;
  }

  String? _validatePhone(String phone) {
    if (phone.isEmpty) return "Phone number is required.";
    final digits = phone.replaceAll(RegExp(r'[\s\-\+\(\)]'), '');
    if (digits.length < 8 || digits.length > 15) {
      return "Enter a valid phone number (8–15 digits).";
    }
    if (!RegExp(r'^\+?[0-9\s\-\(\)]{8,20}$').hasMatch(phone)) {
      return "Phone number contains invalid characters.";
    }
    return null;
  }

  String? _validatePasswordStrength() {
    if (_password.isEmpty)         return "Password is required.";
    if (!_hasMinLength)            return "Password must be at least 8 characters.";
    if (!_hasUppercase)            return "Password must contain an uppercase letter.";
    if (!_hasLowercase)            return "Password must contain a lowercase letter.";
    if (!_hasNumber)               return "Password must contain a number.";
    if (!_hasSpecialCharacter)     return "Password must contain a special character (!@#\$%^&*).";
    return null;
  }

  void _registerUser() async {
    // --- Validation ---
    if (_nameController.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("Full name is required."), backgroundColor: Colors.red),
      );
      return;
    }

    final emailError = _validateEmail(_emailController.text.trim());
    if (emailError != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(emailError), backgroundColor: Colors.red),
      );
      return;
    }

    final phoneError = _validatePhone(_phoneController.text.trim());
    if (phoneError != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(phoneError), backgroundColor: Colors.red),
      );
      return;
    }

    final passwordError = _validatePasswordStrength();
    if (passwordError != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(passwordError), backgroundColor: Colors.red),
      );
      return;
    }

    if (!_agreedToTerms) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("You must agree to the Terms of Service.")),
      );
      return;
    }

    setState(() {
      _isLoading = true;
    });

    try {
      // 1. Register the user
      final userModel = await _authService.registerCustomer(
        _emailController.text.trim(),
        _passwordController.text.trim(),
        _nameController.text.trim(),
        _phoneController.text.trim(),
      );

      if (userModel != null) {
        // 2. Save the vehicle if details provided
        if (_makeController.text.trim().isNotEmpty || _modelController.text.trim().isNotEmpty) {
          final String vehicleName = '${_makeController.text.trim()} ${_modelController.text.trim()}'.trim();
          
          final newVehicleRef = _db.collection('vehicles').doc();
          final vehicle = VehicleModel(
            vehicleId: newVehicleRef.id,
            ownerId: userModel.userId,
            vehicleName: vehicleName.isEmpty ? "My Vehicle" : vehicleName,
            vehicleType: _selectedSizeType,
            plateNumber: _plateController.text.trim(),
            color: _colorController.text.trim().isEmpty ? 'Unknown' : _colorController.text.trim(),
            createdAt: DateTime.now(),
          );

          await newVehicleRef.set(vehicle.toJson());
        }

        // Send verification email then sign out — user must verify before logging in
        await FirebaseAuth.instance.currentUser?.sendEmailVerification();
        await FirebaseAuth.instance.signOut();

        if (mounted) {
          Navigator.pushReplacement(
            context,
            MaterialPageRoute(builder: (context) => const LoginScreen()),
          );
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text(
                "Account created! Check your email to verify your account before logging in.",
              ),
              backgroundColor: Color(0xFF0284C7),
              duration: Duration(seconds: 6),
            ),
          );
        }
      } else {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text("Failed to register. Email may already be in use."), backgroundColor: Colors.red),
          );
        }
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text("Error: $e"), backgroundColor: Colors.red),
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
      }
    }
  }

  Future<void> _handleGoogleLogin() async {
    setState(() => _isLoading = true);
    try {
      UserModel? user = await _authService.signInWithGoogle();
      if (mounted) setState(() => _isLoading = false);

      if (user != null && mounted) {
        Navigator.pushReplacement(context, MaterialPageRoute(builder: (context) => const DashboardScreen()));
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isLoading = false);
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Google Sign Up failed: ${e.toString()}'), backgroundColor: Colors.red));
      }
    }
  }

  Future<void> _handleAppleLogin() async {
    setState(() => _isLoading = true);
    try {
      UserModel? user = await _authService.signInWithApple();
      if (mounted) setState(() => _isLoading = false);

      if (user != null && mounted) {
        Navigator.pushReplacement(context, MaterialPageRoute(builder: (context) => const DashboardScreen()));
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isLoading = false);
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Apple Sign Up failed: ${e.toString()}'), backgroundColor: Colors.red));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      body: LayoutBuilder(
        builder: (context, constraints) {
          if (constraints.maxWidth > 800) {
            return Row(
              children: [
                Expanded(flex: 1, child: _buildLeftColumn()),
                Expanded(flex: 1, child: _buildRightColumn(context)),
              ],
            );
          } else {
            return _buildRightColumn(context);
          }
        },
      ),
    );
  }

  Widget _buildLeftColumn() {
    return Container(
      color: const Color(0xFF0A0A0A),
      padding: const EdgeInsets.symmetric(horizontal: 64.0, vertical: 48.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            height: 48,
            width: 140,
            decoration: BoxDecoration(
              border: Border.all(color: Colors.white24, style: BorderStyle.solid),
            ),
            alignment: Alignment.center,
            child: const Text("LOGO", style: TextStyle(color: Colors.white54, fontSize: 12)),
          ),
          const Spacer(),
          const Text(
            "The smarter way to manage your fleet's\nbrilliance.",
            style: TextStyle(color: Colors.white, fontSize: 32, fontWeight: FontWeight.bold, height: 1.3),
          ),
          const SizedBox(height: 24),
          const Text(
            "Join thousands of enterprise partners who trust HydroStream for\nprecision cleaning and automated maintenance tracking.",
            style: TextStyle(color: Colors.white70, fontSize: 16, height: 1.5),
          ),
          const Spacer(),
          const Text(
            "v2.4.0-ENTERPRISE-STABLE",
            style: TextStyle(color: Color(0xFF475569), fontSize: 12, letterSpacing: 1.0, fontWeight: FontWeight.w600),
          ),
        ],
      ),
    );
  }

  Widget _buildRightColumn(BuildContext context) {
    return Container(
      color: Colors.white,
      child: Column(
        children: [
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 48.0, vertical: 48.0),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 460),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const Text(
                        "Create your account",
                        style: TextStyle(fontSize: 28, fontWeight: FontWeight.bold, color: Color(0xFF0F172A)),
                      ),
                      const SizedBox(height: 8),
                      const Text(
                        "Start managing your automotive assets today.",
                        style: TextStyle(fontSize: 15, color: Color(0xFF64748B)),
                      ),
                      const SizedBox(height: 32),
                      Row(
                        children: [
                          Expanded(
                            child: _buildSocialButton(icon: Icons.g_mobiledata, text: "Google", onPressed: _isLoading ? () {} : _handleGoogleLogin),
                          ),
                          const SizedBox(width: 16),
                          Expanded(
                            child: _buildSocialButton(icon: Icons.apple, text: "Apple", onPressed: _isLoading ? () {} : _handleAppleLogin),
                          ),
                        ],
                      ),
                      const SizedBox(height: 32),
                      Row(
                        children: [
                          const Expanded(child: Divider(color: Color(0xFFE2E8F0))),
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 16.0),
                            child: Text(
                              "OR CONTINUE WITH EMAIL",
                              style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Color(0xFF94A3B8), letterSpacing: 1.0),
                            ),
                          ),
                          const Expanded(child: Divider(color: Color(0xFFE2E8F0))),
                        ],
                      ),
                      const SizedBox(height: 32),
                      _buildTextField("Full Name", "John Doe", controller: _nameController),
                      const SizedBox(height: 16),
                      Row(
                        children: [
                          Expanded(child: _buildTextField("Email Address", "john@enterprise.com", controller: _emailController)),
                          const SizedBox(width: 16),
                          Expanded(child: _buildTextField("Phone Number", "+1 (555) 000-0000", controller: _phoneController)),
                        ],
                      ),
                      const SizedBox(height: 16),
                      _buildPasswordField(),
                      const SizedBox(height: 8),
                      _buildPasswordStrengthIndicator(),
                      const SizedBox(height: 24),
                      _buildVehicleSetup(),
                      const SizedBox(height: 24),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          SizedBox(
                            width: 20,
                            height: 20,
                            child: Checkbox(
                              value: _agreedToTerms,
                              onChanged: (val) {
                                setState(() {
                                  _agreedToTerms = val ?? false;
                                });
                              },
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(4)),
                              side: const BorderSide(color: Color(0xFFCBD5E1)),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: RichText(
                              text: const TextSpan(
                                style: TextStyle(color: Color(0xFF64748B), fontSize: 13),
                                children: [
                                  TextSpan(text: "I agree to the "),
                                  TextSpan(text: "Terms of Service", style: TextStyle(color: Color(0xFF0284C7))),
                                  TextSpan(text: " and "),
                                  TextSpan(text: "Privacy Policy", style: TextStyle(color: Color(0xFF0284C7))),
                                  TextSpan(text: "."),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 32),
                      SizedBox(
                        width: double.infinity,
                        height: 48,
                        child: ElevatedButton(
                          onPressed: (_isLoading || !_passwordValid || !_agreedToTerms)
                              ? null
                              : _registerUser,
                          style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFF020617),
                            foregroundColor: Colors.white,
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
                            elevation: 0,
                          ),
                          child: _isLoading 
                            ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                            : const Text("Complete Registration", style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
                        ),
                      ),
                      const SizedBox(height: 24),
                      Center(
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            const Text("Already have an account? ", style: TextStyle(color: Color(0xFF64748B), fontSize: 14)),
                            GestureDetector(
                              onTap: () {
                                Navigator.pushReplacement(context, MaterialPageRoute(builder: (context) => LoginScreen()));
                              },
                              child: const Text("Log in", style: TextStyle(color: Color(0xFF0284C7), fontWeight: FontWeight.w600, fontSize: 14)),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          const Divider(height: 1, color: Color(0xFFF1F5F9)),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 24.0),
            child: Wrap(
              alignment: WrapAlignment.center,
              spacing: 48,
              runSpacing: 16,
              children: [
                _buildFooterIconText(Icons.lock_outline, "256-bit SSL"),
                _buildFooterIconText(Icons.verified_user_outlined, "GDPR Compliant"),
                _buildFooterIconText(Icons.headset_mic_outlined, "24/7 Support"),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSocialButton({required IconData icon, required String text, required VoidCallback onPressed}) {
    return OutlinedButton.icon(
      onPressed: onPressed,
      icon: Icon(icon, color: const Color(0xFF0F172A), size: 20),
      label: Text(text, style: const TextStyle(color: Color(0xFF0F172A), fontWeight: FontWeight.w600, fontSize: 14)),
      style: OutlinedButton.styleFrom(
        padding: const EdgeInsets.symmetric(vertical: 14),
        side: const BorderSide(color: Color(0xFFE2E8F0)),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
      ),
    );
  }

  Widget _buildTextField(String label, String hint, {bool obscureText = false, TextEditingController? controller}) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Color(0xFF334155))),
        const SizedBox(height: 8),
        SizedBox(
          height: 44,
          child: TextField(
            controller: controller,
            obscureText: obscureText,
            style: const TextStyle(fontSize: 14, color: Color(0xFF0F172A)),
            decoration: InputDecoration(
              hintText: hint,
              hintStyle: const TextStyle(color: Color(0xFF94A3B8), fontSize: 14),
              contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 0),
              enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(6), borderSide: const BorderSide(color: Color(0xFFE2E8F0))),
              focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(6), borderSide: const BorderSide(color: Color(0xFF0EA5E9))),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildPasswordField() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          "Password",
          style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Color(0xFF334155)),
        ),
        const SizedBox(height: 8),
        SizedBox(
          height: 44,
          child: TextField(
            controller: _passwordController,
            obscureText: !_passwordVisible,
            style: const TextStyle(fontSize: 14, color: Color(0xFF0F172A)),
            decoration: InputDecoration(
              hintText: "••••••••",
              hintStyle: const TextStyle(color: Color(0xFF94A3B8), fontSize: 14),
              contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 0),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(6),
                borderSide: BorderSide(
                  color: _password.isNotEmpty && !_passwordValid
                      ? Colors.red.shade300
                      : const Color(0xFFE2E8F0),
                ),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(6),
                borderSide: BorderSide(
                  color: _password.isNotEmpty && !_passwordValid
                      ? Colors.red
                      : const Color(0xFF0EA5E9),
                ),
              ),
              suffixIcon: IconButton(
                icon: Icon(
                  _passwordVisible ? Icons.visibility_off_outlined : Icons.visibility_outlined,
                  color: const Color(0xFF94A3B8),
                  size: 20,
                ),
                onPressed: () => setState(() => _passwordVisible = !_passwordVisible),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildPasswordStrengthIndicator() {
    if (_password.isEmpty) return const SizedBox.shrink();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 4),
        _buildRequirementRow(_hasMinLength,        "At least 8 characters"),
        _buildRequirementRow(_hasUppercase,        "Uppercase letter (A–Z)"),
        _buildRequirementRow(_hasLowercase,        "Lowercase letter (a–z)"),
        _buildRequirementRow(_hasNumber,           "Number (0–9)"),
        _buildRequirementRow(_hasSpecialCharacter, "Special character (!@#\$%^&*)"),
      ],
    );
  }

  Widget _buildRequirementRow(bool met, String label) {
    return Padding(
      padding: const EdgeInsets.only(top: 4),
      child: Row(
        children: [
          Icon(
            met ? Icons.check_circle : Icons.radio_button_unchecked,
            size: 14,
            color: met ? const Color(0xFF16A34A) : const Color(0xFF94A3B8),
          ),
          const SizedBox(width: 6),
          Text(
            label,
            style: TextStyle(
              fontSize: 12,
              color: met ? const Color(0xFF16A34A) : const Color(0xFF64748B),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildVehicleSetup() {
    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: const Color(0xFFF8FAFC),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.directions_car_outlined, color: Color(0xFF0284C7), size: 22),
              const SizedBox(width: 12),
              const Text("First Vehicle Setup", style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: Color(0xFF0F172A))),
            ],
          ),
          const SizedBox(height: 8),
          const Text("Add your primary vehicle to enable quick bookings immediately.", style: TextStyle(fontSize: 13, color: Color(0xFF64748B))),
          const SizedBox(height: 20),
          Row(
            children: [
              Expanded(child: _buildTextField("Make", "Tesla", controller: _makeController)),
              const SizedBox(width: 16),
              Expanded(child: _buildTextField("Model", "Model S", controller: _modelController)),
            ],
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(child: _buildTextField("License Plate", "ABC-1234", controller: _plateController)),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text("Size Type", style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Color(0xFF334155))),
                    const SizedBox(height: 8),
                    Container(
                      height: 44,
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(color: const Color(0xFFE2E8F0)),
                        color: Colors.white,
                      ),
                      child: DropdownButtonHideUnderline(
                        child: DropdownButton<String>(
                          value: _selectedSizeType,
                          isExpanded: true,
                          icon: const Icon(Icons.keyboard_arrow_down, color: Color(0xFF64748B)),
                          style: const TextStyle(fontSize: 14, color: Color(0xFF0F172A)),
                          items: <String>['Sedan', 'SUV', 'Truck', 'Van'].map((String value) {
                            return DropdownMenuItem<String>(value: value, child: Text(value));
                          }).toList(),
                          onChanged: (String? newValue) {
                            if (newValue != null) {
                              setState(() {
                                _selectedSizeType = newValue;
                              });
                            }
                          },
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(child: _buildTextField("Color", "White", controller: _colorController)),
              const SizedBox(width: 16),
              Expanded(child: Container()), // empty space for alignment
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildFooterIconText(IconData icon, String text) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 16, color: const Color(0xFF94A3B8)),
        const SizedBox(width: 8),
        Text(text, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: Color(0xFF94A3B8), letterSpacing: 0.5)),
      ],
    );
  }
}
