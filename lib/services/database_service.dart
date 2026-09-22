import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

class DatabaseService {
  final FirebaseFirestore _db = FirebaseFirestore.instance;
  final FirebaseAuth _auth = FirebaseAuth.instance;

  /// Checks if a standard matric number entry year and serial combination is already taken.
  /// Prevents: 125/22/1/0024 and 125/22/2/0024 from existing concurrently.
  Future<bool> isMatricNumberTaken(String matricTail) async {
    try {
      final String cleanTail = matricTail.trim();
      final List<String> parts = cleanTail.split('/');

      if (parts.length < 3) return false;

      String entryYear = parts[0];   // e.g., "22"
      if (entryYear.length == 2){
        entryYear = '20$entryYear';
      }
      final String serialNumber = parts[2]; // e.g., "0024"

      final QuerySnapshot result = await _db
          .collection('users')
          .where('entryYear', isEqualTo: entryYear)
          .where('serialNumber', isEqualTo: serialNumber)
          .limit(1)
          .get();

      return result.docs.isNotEmpty;
    } catch (e) {
      print('Error verifying matric number uniqueness: $e');
      rethrow;
    }
  }

  /// 🔍 Step 2: Checks if a JAMB Registration Number is already associated with an account.
  Future<bool> isJambNumberTaken(String jambNo) async {
    try {
      final String cleanJamb = jambNo.trim().toUpperCase();

      final QuerySnapshot result = await _db
          .collection('users')
          .where('jambNumber', isEqualTo: cleanJamb)
          .limit(1)
          .get();

      return result.docs.isNotEmpty;
    } catch (e) {
      print('Error verifying JAMB number uniqueness: $e');
      rethrow;
    }
  }

  /// Saves the student's onboarded data into Firestore using their unique Google UID.
  /// Handles both dynamic JAMB placeholders (100L) and official structural Matric records.
  Future<void> saveStudentProfile({
    required String matricNumber,
    required String department,
    required String level,
    String? jambNumber, // 👈 Optional parameter added to gracefully catch freshman identifiers
  }) async {
    try {
      // 1. Fetch the active Google Session credentials
      String? uid = _auth.currentUser?.uid;
      String? email = _auth.currentUser?.email;
      String? displayName = _auth.currentUser?.displayName;

      if (uid == null) {
        throw Exception('No authenticated user account session found.');
      }
      final String rawDigits = level.split(' ')[0].trim();
      // Initialize the data payload with universal properties

      final Map<String, dynamic> userPayload = {
        'uid': uid,
        'email': email,
        'fullName': displayName ?? 'Tech-U Student',
        'department': department,
        'level': '$rawDigits Level',
        'isOnboarded': true,
        'createdAt': FieldValue.serverTimestamp(),
      };

      // 2. Fork logic depending on whether user is onboarding via JAMB or Matric
      if (jambNumber != null && matricNumber == 'PENDING') {
        // --- 100L Freshman Route ---
        userPayload['identifierType'] = 'jamb';
        userPayload['jambNumber'] = jambNumber.trim().toUpperCase();
        userPayload['matricNumber'] = 'PENDING';

        // Use the first 4 digits of the JAMB number as entry year metadata
        userPayload['entryYear'] = jambNumber.trim().substring(0, 4);
        userPayload['serialNumber'] = 'PENDING';
        // int calculateLevel = DateTime.now().year - int.parse(jambNumber); //subtract current year from enrtyYear
        //calculates level from jamb number and passes to firestore
        // userPayload['level'] = '${calculateLevel}00 Level'; 
        //these lines are commented out because,
        //they cause database exception at the databse end at the jamb ID point
      } else {
        // --- Standard Upperclassmen / Late 100L Route ---
        final String cleanMatric = matricNumber.trim();
        final List<String> parts = cleanMatric.split('/');
        if (parts.length < 3) {
          throw Exception('Malformed matric number layout structure detected.');
        }

        userPayload['identifierType'] = 'matric';
        userPayload['matricNumber'] = '125/${cleanMatric.toUpperCase()}';
        //convert 22 to full 4 digit year
        String rawYear = parts[0];
        String entryYear = rawYear.length == 2 ? '20$rawYear' : rawYear;       // e.g. "22"

        userPayload['entryYear'] = entryYear;
        userPayload['serialNumber'] = parts[2];    // e.g. "0042"
        userPayload['jambNumber'] = 'NONE';        // Clear field for standardized schema consistency

        int calculateLevel = DateTime.now().year - int.parse(entryYear);
        //calculates level from jamb number and passes to firestore
        userPayload['level'] = '${calculateLevel}00 Level';

      }

      // 3. Push payload directly to Firestore /users/UID
      DocumentReference userDoc = _db.collection('users').doc(uid);
      await userDoc.set(userPayload, SetOptions(merge: true));

    } catch (e) {
      print('Fatal exception inside database profile payload transfer: $e');
      rethrow;
    }
  }
}