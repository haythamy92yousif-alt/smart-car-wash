import 'package:cloud_firestore/cloud_firestore.dart';
import '../models/loyalty_model.dart';

class LoyaltyService {
  final FirebaseFirestore _db = FirebaseFirestore.instance;

  Future<LoyaltyModel?> getUserLoyalty(String userId) async {
    try {
      QuerySnapshot snapshot = await _db
          .collection('loyalty')
          .where('userId', isEqualTo: userId)
          .limit(1)
          .get();

      if (snapshot.docs.isNotEmpty) {
        return LoyaltyModel.fromJson(
            snapshot.docs.first.data() as Map<String, dynamic>,
            snapshot.docs.first.id);
      }
      return null;
    } catch (e) {
      print('Error fetching loyalty data: $e');
      return null;
    }
  }

  Future<void> awardPoints(String userId, int pointsToAdd) async {
    try {
      LoyaltyModel? currentLoyalty = await getUserLoyalty(userId);

      if (currentLoyalty != null) {
        await _db.collection('loyalty').doc(currentLoyalty.loyaltyId).update({
          'totalPoints': currentLoyalty.totalPoints + pointsToAdd,
          'availablePoints': currentLoyalty.availablePoints + pointsToAdd,
          'lastUpdated': DateTime.now().toIso8601String(),
        });
      } else {
        // Initialize if not exists
        LoyaltyModel newLoyalty = LoyaltyModel(
          loyaltyId: '',
          userId: userId,
          totalPoints: pointsToAdd,
          redeemedPoints: 0,
          availablePoints: pointsToAdd,
          lastUpdated: DateTime.now(),
        );
        await _db.collection('loyalty').add(newLoyalty.toJson());
      }
    } catch (e) {
      print('Error awarding points: $e');
    }
  }
}
