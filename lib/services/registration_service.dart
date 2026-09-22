import 'package:cloud_firestore/cloud_firestore.dart';

class RegistrationService {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;

  /// Dynamically calculates a student's academic level based on a single entry year integer.
  /// Example: entryYear = 2025, currentSessionYear = 2025 -> Year 1 -> 100 Level
  /// Example: entryYear = 2025, currentSessionYear = 2026 -> Year 2 -> 200 Level
  int calculateCurrentLevel({required int entryYear, required String currentSession}) {
    try {
      // 1. Extract the starting year of the current active session (e.g., "2026.2027" -> 2026)
      final int currentYear = int.parse(currentSession.split('.').first);

      // 2. Calculate the difference (e.g., 2026 - 2025 = 1)
      final int yearDifference = currentYear - entryYear;

      // 3. Shift the baseline so that the first year equals 1 instead of 0
      final int academicYearCount = yearDifference + 1;

      // 4. Multiply out the 100-level increments (Year 1 -> 100L, Year 2 -> 200L, etc.)
      int calculatedLevel = academicYearCount * 100;

      // Safe guard constraints to handle edge cases
      if (calculatedLevel < 100) return 100;
      if (calculatedLevel > 500) return 500; // Adjust if your program max is 400

      return calculatedLevel;
    } catch (_) {
      return 100; // Safe fallback
    }
  }

  /// Validates if a student is clear to register courses for the current period.
  /// Returns a Map containing the eligibility status, unit boundaries, and error messages.
  Future<Map<String, dynamic>> validateRegistrationEligibility(String department) async {
    try {
      final metadataDoc = await _firestore
          .collection('academicCalendar')
          .doc('metadata')
          .get();

      if(!metadataDoc.exists) {
        return {
          'isEligible' : false,
          'message': 'Academic calendar metadata not found. Contact the developer',
        };
      }

      final metadata = metadataDoc.data()!;
      final String sessionKey = metadata['activeSession'];
      final String activeSemester = metadata['activeSemester'];
      final String semesterKey = 
          activeSemester.toLowerCase() == 'first'
            ? 'firstSemester'
            : 'secondSemester';
      final bool registrationOpen = metadata['registrationOpen'] ?? false;

      // 2. Fetch the Academic Calendar Window from Firestore
      final calendarDoc = await _firestore.collection('academicCalendar').doc(sessionKey).get();
      if (!calendarDoc.exists) {
        return {
          'isEligible': false,
          'message': 'Academic calendar parameters for session $sessionKey not configured.',
        };
      }

      final calendarData = calendarDoc.data();
      final semesterWindow = calendarData?[semesterKey] as Map<String, dynamic>?;

      if (semesterWindow == null) {
        return {
          'isEligible': false,
          'message': 'Configuration missing for $semesterKey.',
        };
      }

      // 3. Evaluate Date Bounds
      if (!registrationOpen) {
        return {
          'isEligible': false,
          'message': 'Course registration is currently closed.',
        };
      }
      

      // 4. Fetch Department-Specific Registration Unit Rules
      final rulesDoc = await _firestore.collection('systemConfig').doc('registrationRules').get();
      if (!rulesDoc.exists) {
        return {
          'isEligible': false,
          'message': 'Global unit registration policies could not be verified.',
        };
      }

      final rulesData = rulesDoc.data();
      // Safe fallback lookup using the "Default" key if the department map matching fails
      final deptRules = rulesData?[department] as Map<String, dynamic>? ?? rulesData?['Default'] as Map<String, dynamic>?;

      if (deptRules == null) {
        return {
          'isEligible': false,
          'message': 'Unit constraints for department "$department" are undefined.',
        };
      }

      final int minUnits = deptRules['minUnits'] ?? 9;
      final int maxUnits = deptRules['maxUnits'] ?? 22;

      // Everything passes safely! Return values back to UI/Controller layer
      return {
        'isEligible': true,
        'minUnits': minUnits,
        'maxUnits': maxUnits,
        'academicYear': sessionKey, 
        'semester': semesterKey == 'firstSemester' ? 'First' : 'Second',
        'message': 'Eligibility checks passed successfully.',
      };

    } catch (e) {
      return {
        'isEligible': false,
        'message': 'An internal connection error occurred: $e',
      };
    }
  }

  /// Submits the selected course packet to the student's sub-collection in Firestore
  Future<bool> submitCourseRegistration({
    required String studentUid,
    required String academicYear,
    required String semester,
    required int level,
    required String department,
    required int totalUnits,
    required List<Map<String, dynamic>> coursesList,
  }) async {
    try {
      // Generate a predictable document ID for the session (e.g., "2026.2027_First")
      final String semesterDocId = "${academicYear.replaceAll('/', '.')}_$semester";

      final DocumentReference registrationRef = _firestore
          .collection('users')
          .doc(studentUid)
          .collection('registeredCourses')
          .doc(semesterDocId);

      // Compile the comprehensive payload packet
      final Map<String, dynamic> registrationPayload = {
        'studentUid': studentUid,
        'department': department,
        'level': level,
        'academicYear': academicYear,
        'semester': semester,
        'totalUnits': totalUnits,
        'submittedAt': FieldValue.serverTimestamp(), // Uses Firebase network time for integrity
        'isApproved': false, 
        'courses': coursesList,
      };

      // Write data to Firestore
      await registrationRef.set(registrationPayload);
      return true;
    } catch (e) {
      print("Registration write failure: $e");
      return false;
    }
  }
}