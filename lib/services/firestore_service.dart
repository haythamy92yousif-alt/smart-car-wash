import 'package:cloud_firestore/cloud_firestore.dart';

class FirestoreService {
  final FirebaseFirestore _db = FirebaseFirestore.instance;

  // Get Document
  Future<DocumentSnapshot> getDocument(String collection, String documentId) async {
    return await _db.collection(collection).doc(documentId).get();
  }

  // Add Document (Auto ID)
  Future<DocumentReference> addDocument(String collection, Map<String, dynamic> data) async {
    return await _db.collection(collection).add(data);
  }

  // Set Document (Custom ID)
  Future<void> setDocument(String collection, String documentId, Map<String, dynamic> data) async {
    return await _db.collection(collection).doc(documentId).set(data);
  }

  // Update Document
  Future<void> updateDocument(String collection, String documentId, Map<String, dynamic> data) async {
    return await _db.collection(collection).doc(documentId).update(data);
  }

  // Delete Document
  Future<void> deleteDocument(String collection, String documentId) async {
    return await _db.collection(collection).doc(documentId).delete();
  }
}
