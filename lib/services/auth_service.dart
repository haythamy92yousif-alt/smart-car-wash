import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import '../models/user_model.dart';

class AuthService {
  final FirebaseAuth _auth = FirebaseAuth.instance;
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;

  // Get current user
  User? get currentUser => _auth.currentUser;

  // Stream of auth state changes
  Stream<User?> get authStateChanges => _auth.authStateChanges();

  // Sign in
  Future<UserModel?> signInWithEmailAndPassword(String email, String password) async {
    try {
      UserCredential result = await _auth.signInWithEmailAndPassword(email: email, password: password);
      User? user = result.user;
      
      if (user != null) {
        return await getUserDetails(user.uid);
      }
      return null;
    } catch (e) {
      print(e.toString());
      throw e;
    }
  }

  // Sign in with Google
  Future<UserModel?> signInWithGoogle() async {
    try {
      final GoogleAuthProvider googleProvider = GoogleAuthProvider();
      final UserCredential result = await _auth.signInWithPopup(googleProvider);
      
      User? user = result.user;
      if (user != null) {
        UserModel? existingUser = await getUserDetails(user.uid);
        if (existingUser != null) {
          return existingUser;
        } else {
          UserModel newUser = UserModel(
            userId: user.uid,
            fullName: user.displayName ?? "User",
            email: user.email ?? "",
            phoneNumber: user.phoneNumber ?? "",
            role: 'customer',
            createdAt: DateTime.now(),
          );
          await _firestore.collection('users').doc(user.uid).set(newUser.toJson());
          return newUser;
        }
      }
      return null;
    } catch (e) {
      print(e.toString());
      throw e;
    }
  }

  // Sign in with Apple
  Future<UserModel?> signInWithApple() async {
    try {
      final OAuthProvider appleProvider = OAuthProvider('apple.com');
      final UserCredential result = await _auth.signInWithPopup(appleProvider);
      
      User? user = result.user;
      if (user != null) {
        UserModel? existingUser = await getUserDetails(user.uid);
        if (existingUser != null) {
          return existingUser;
        } else {
          UserModel newUser = UserModel(
            userId: user.uid,
            fullName: user.displayName ?? "Apple User",
            email: user.email ?? "",
            phoneNumber: user.phoneNumber ?? "",
            role: 'customer',
            createdAt: DateTime.now(),
          );
          await _firestore.collection('users').doc(user.uid).set(newUser.toJson());
          return newUser;
        }
      }
      return null;
    } catch (e) {
      print(e.toString());
      throw e;
    }
  }

  // Register Customer
  Future<UserModel?> registerCustomer(String email, String password, String fullName, String phoneNumber) async {
    try {
      UserCredential result = await _auth.createUserWithEmailAndPassword(email: email, password: password);
      User? user = result.user;

      if (user != null) {
        UserModel newUser = UserModel(
          userId: user.uid,
          fullName: fullName,
          email: email,
          phoneNumber: phoneNumber,
          role: 'customer',
          createdAt: DateTime.now(),
        );

        // Save user to Firestore
        await _firestore.collection('users').doc(user.uid).set(newUser.toJson());
        return newUser;
      }
      return null;
    } catch (e) {
      print(e.toString());
      return null;
    }
  }

  // Get User Details from Firestore
  Future<UserModel?> getUserDetails(String uid) async {
    try {
      DocumentSnapshot doc = await _firestore.collection('users').doc(uid).get();
      if (doc.exists) {
        return UserModel.fromJson(doc.data() as Map<String, dynamic>, doc.id);
      }
      return null;
    } catch (e) {
      print(e.toString());
      return null;
    }
  }

  // Sign out
  Future<void> signOut() async {
    try {
      return await _auth.signOut();
    } catch (e) {
      print(e.toString());
      return null;
    }
  }
}
