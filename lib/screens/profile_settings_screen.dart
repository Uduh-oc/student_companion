import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:student_companion/widgets/student_qr_passport.dart';
import 'package:student_companion/screens/course_registration_screen.dart';
import '../services/registration_service.dart';

// Universal utility helper class to manage academic tracking parameters
class StudentAcademicUtils {
  /// Real-time session calculation engine.
  /// Subtracts entry year from current year and shifts +1 if current month is October or above.
  static String calculateCurrentLevel(
    dynamic entryYearRaw,
    String fallbackLevel,
  ) {
    if (entryYearRaw == null) return fallbackLevel;

    try {
      int entryYear = int.parse(entryYearRaw.toString());
      DateTime now = DateTime.now();
      int currentYear = now.year;
      int currentMonth = now.month;

      // Base year difference
      int calculatedLevel = currentYear - entryYear;

      // Shift to the next level automatically starting October 1st (Beginning of session)
      if (currentMonth >= 10) {
        calculatedLevel += 1;
      }

      if (calculatedLevel <= 0) return "100 Level";
      return "${calculatedLevel}00 Level";
    } catch (e) {
      return fallbackLevel;
    }
  }
}

class ProfileSettingsScreen extends StatefulWidget {
  const ProfileSettingsScreen({super.key});

  @override
  State<ProfileSettingsScreen> createState() => _ProfileSettingsScreenState();
}

class _ProfileSettingsScreenState extends State<ProfileSettingsScreen> {
  Map<String, dynamic>? _studentData;

   void _navigateToModule(String moduleName) {
    final User? user = _auth.currentUser;

    if (moduleName == 'Course Registration' && user != null) {
      final String department =
          _studentData?['department'] ?? 'Computer Science';
      final String uid = user.uid;

      final dynamic rawEntryYear = _studentData?['entryYear'] ?? 2026;
      final int entryYearAsInt = rawEntryYear is int
          ? rawEntryYear
          : (int.tryParse(rawEntryYear.toString()) ?? 2026);

      final String currentActiveSession = "2025.2026";

      final RegistrationService service = RegistrationService();
      final int automatedLevel = service.calculateCurrentLevel(
        entryYear: entryYearAsInt,
        currentSession: currentActiveSession,
      );

      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (context) => CourseRegistrationScreen(
            studentDepartment: department,
            studentUid: uid,
            studentLevel: automatedLevel,
          ),
        ),
      );
    }
  }

  final FirebaseAuth _auth = FirebaseAuth.instance;
  final FirebaseFirestore _db = FirebaseFirestore.instance;

  Future<DocumentSnapshot<Map<String, dynamic>>> _getUserProfile() async {
    final uid = _auth.currentUser?.uid;
    if (uid == null) {
      throw Exception("No authenticated session found.");
    }
    return await _db.collection('users').doc(uid).get();
  }

  @override
  Widget build(BuildContext context) {
    const Color brandTanBg = Color(0xFFF2EFE9);
    const Color accentCream = Color(0xFFF3D5B5);
    const Color brandPillOrange = Color(0xFFF5B070);
    const Color textDark = Color(0xFF2C2C2C);
    const Color brandPrimaryRed = Color(0xFFE53935);

    return Scaffold(
      backgroundColor: brandTanBg,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(
            Icons.arrow_back_ios_new_rounded,
            color: textDark,
            size: 20,
          ),
          onPressed: () => Navigator.of(context).pop(),
        ),
      ),
      body: SafeArea(
        child: FutureBuilder<DocumentSnapshot<Map<String, dynamic>>>(
          future: _getUserProfile(),
          builder: (context, snapshot) {
            if (snapshot.connectionState == ConnectionState.waiting) {
              return const Center(
                child: CircularProgressIndicator(
                  valueColor: AlwaysStoppedAnimation<Color>(Color(0xFFF5B070)),
                ),
              );
            }

            if (snapshot.hasError ||
                !snapshot.hasData ||
                !snapshot.data!.exists) {
              return Center(
                child: Text(
                  "Error Pulling Profile Data.",
                  style: TextStyle(
                    color: brandPrimaryRed,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              );
            }

            final data = snapshot.data!.data()!;
            final String fullName = data['fullName'] ?? 'Tech-U Student';
            final String department = data['department'] ?? 'Unassigned Dept';
            final String databaseLevel = data['level'] ?? '100 Level';
            final dynamic entryYearRaw = data['entryYear'];

            final String matricDisplay = data['matricNumber'] ?? 'PENDING';
            final String jambDisplay = data['jambNumber'] ?? 'NONE';
            final String identifierDisplay = (matricDisplay == 'PENDING')
                ? jambDisplay
                : matricDisplay;

            // Compute dynamic level via our central utility engine
            final String computedLevel =
                StudentAcademicUtils.calculateCurrentLevel(
                  entryYearRaw,
                  databaseLevel,
                );

            List<String> nameParts = fullName.split(' ');
            String firstName = nameParts[0];
            String lastName = nameParts.length > 1
                ? nameParts.sublist(1).join(' ')
                : '';

            // Dynamic Degree Parsing Layout
            String degreeSubtitle = '';
            if (department.contains('Bachelor of')) {
              degreeSubtitle = department;
            } else if (department == 'Software Engineering'){
              degreeSubtitle = 'Bachelor of Science in Software Engineering';
            } else if (department.contains('Engineering')) {
              degreeSubtitle = 'Bachelor of Engineering in $department';
            } else if (department.contains('Nursing')) {
              degreeSubtitle = 'Bachelor of Nursing Science';
            } else if (department.contains('Medical Laboratory')) {
              degreeSubtitle = 'Bachelor of Medical Laboratory Science';
            } else {
              degreeSubtitle = 'Bachelor of Science in $department';
            }

            // Prep raw data bundle to feed into QR generation later
            final Map<String, String> qrPassportPayload = {
              'fullName': fullName,
              'identifier': identifierDisplay,
              'department': department,
              'level': computedLevel,
            };

            return CustomScrollView(
              physics: const BouncingScrollPhysics(),
              slivers: [
                SliverPadding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 24.0,
                    vertical: 8.0,
                  ),
                  sliver: SliverList(
                    delegate: SliverChildListDelegate([
                      _buildIdentityHeader(
                        creamBg: accentCream,
                        brownColor: brandPillOrange,
                        darkTextColor: textDark,
                        firstName: firstName,
                        lastName: lastName,
                        idString: identifierDisplay,
                        level: computedLevel,
                        degreeInfo: degreeSubtitle,
                        qrDataBundle: qrPassportPayload, // Ready for extraction
                      ),
                      const SizedBox(height: 36),
                      _buildSettingsGroup(
                        accentCream,
                       textDark, 
                      ),
                    ]),
                  ),
                ),
                SliverFillRemaining(
                  hasScrollBody: false,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(24.0, 24.0, 24.0, 16.0),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        _buildFooterActions(
                          accentCream,
                          textDark,
                          brandPrimaryRed,
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  // ==========================================
  // DYNAMIC IDENTITY HEADER BLOCK (TOP)
  // ==========================================
  Widget _buildIdentityHeader({
    required Color creamBg,
    required Color brownColor,
    required Color darkTextColor,
    required String firstName,
    required String lastName,
    required String idString,
    required String level,
    required String degreeInfo,
    required Map<String, String> qrDataBundle,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Stack(
              alignment: Alignment.center,
              children: [
                SizedBox(
                  width: 125,
                  height: 125,
                  child: Image.asset(
                    'assets/images/techu_logo_gear.png',
                    fit: BoxFit.contain,
                  ),
                ),
                Positioned(
                  top: 23,
                  left: 29,
                  child: Container(
                    width: 76,
                    height: 76,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: brownColor,
                      border: Border.all(color: Colors.white, width: 1.5),
                    ),
                    child: ClipOval(
                      child: _auth.currentUser?.photoURL != null
                          ? Image.network(
                              _auth.currentUser!.photoURL!,
                              fit: BoxFit.cover,
                            )
                          : const Icon(
                              Icons.person_rounded,
                              size: 50,
                              color: Colors.white,
                            ),
                    ),
                  ),
                ),
                Positioned(
                  bottom: 12,
                  right: 12,
                  child: Container(
                    padding: const EdgeInsets.all(5),
                    decoration: BoxDecoration(
                      color: darkTextColor,
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: const Icon(
                      Icons.edit_rounded,
                      size: 12,
                      color: Colors.white,
                    ),
                  ),
                ),
              ],
            ),

            // QRcode block
            Column(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                StudentQrPassport(
                  qrDataBundle: qrDataBundle,
                  brandColor: brownColor,
                  size: 90,
                ),
                const SizedBox(height: 6),
                Text(
                  idString,
                  style: TextStyle(
                    color: brownColor,
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.3,
                  ),
                ),
              ],
            ),
          ],
        ),
        const SizedBox(height: 24),
        Text(
          firstName,
          style: TextStyle(
            color: darkTextColor,
            fontSize: 28,
            fontWeight: FontWeight.w800,
            height: 1.1,
          ),
        ),
        if (lastName.isNotEmpty)
          Text(
            lastName,
            style: TextStyle(
              color: brownColor,
              fontSize: 28,
              fontWeight: FontWeight.w800,
              fontStyle: FontStyle.italic,
              height: 1.1,
            ),
          ),
        const SizedBox(height: 6),
        Text(
          '$level • $degreeInfo',
          style: TextStyle(
            color: darkTextColor.withValues(alpha: 0.7),
            fontSize: 18,
            fontWeight: FontWeight.w600,
            height: 1.2,
          ),
        ),
      ],
    );
  }

  // ==========================================
  // Settings Block (middle)
  // ==========================================

  Widget _buildSettingsGroup(
    Color creamBg,
    Color darkTextColor,
  ) {
    
    return Container(
      decoration: BoxDecoration(
        color: creamBg,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        children: [
          ListTile(
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 16,
              vertical: 2,
            ),
            leading: Icon(Icons.school_rounded, color: darkTextColor, size: 24),
            title: Text(
              'Course Registration',
              style: TextStyle(
                color: darkTextColor,
                fontWeight: FontWeight.w800,
                fontSize: 18,
              ),
            ),
            onTap: () => _navigateToModule(
              'Course Registration'
            ),
          ),
          const Divider(color: Colors.white54, height: 1, thickness: 4),
          ListTile(
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 16,
              vertical: 2,
            ),
            leading: Icon(Icons.calendar_month, color: darkTextColor, size: 24),
            title: Text(
              'Academic Calendar',
              style: TextStyle(
                color: darkTextColor,
                fontWeight: FontWeight.w800,
                fontSize: 18,
              ),
            ),
            onTap: () {
              // Terminal tracking flag
              debugPrint(
                'LOG: Academic Calendar selected. Feature pipeline is not yet active.',
              );

              // Immediate context user warning UI response
              ScaffoldMessenger.of(context).clearSnackBars();
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                  content: Text(
                    'Academic Calendar implementation is not yet active.',
                  ),
                  duration: Duration(seconds: 2),
                ),
              );
            },
          ),
          const Divider(color: Colors.white54, height: 1, thickness: 4),
          ListTile(
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 16,
              vertical: 2,
            ),
            leading: Icon(Icons.school_rounded, color: darkTextColor, size: 24),
            title: Text(
              'My Department',
              style: TextStyle(
                color: darkTextColor,
                fontWeight: FontWeight.w800,
                fontSize: 18,
              ),
            ),
            onTap: () {
              // Terminal tracking flag
              debugPrint(
                'LOG: My Department metadata view selected. Feature pipeline is not yet active.',
              );

              // Immediate context user warning UI response
              ScaffoldMessenger.of(context).clearSnackBars();
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                  content: Text(
                    'Department database records are not yet active.',
                  ),
                  duration: Duration(seconds: 2),
                ),
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _buildFooterActions(
    Color creamBg,
    Color darkTextColor,
    Color logoutColor,
  ) {
    final Color darkPillBg = const Color(0xFF5A5A5A).withValues(alpha: 0.8);

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        _buildCapsuleButton(
          title: 'Feedback',
          icon: Icons.feedback_outlined,
          bgColor: creamBg,
          textColor: darkTextColor,
        ),
        const SizedBox(height: 10),
        _buildCapsuleButton(
          title: 'Report a Bug',
          icon: Icons.bug_report_outlined,
          bgColor: darkPillBg,
          textColor: creamBg,
        ),
        const SizedBox(height: 12),
        Text(
          'Student Companion App • 1.0',
          style: TextStyle(
            color: darkTextColor.withValues(alpha: 0.4),
            fontSize: 11,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 16),
        InkWell(
          onTap: () async {
            await _auth.signOut();
            if (mounted) {
              Navigator.of(context).popUntil((route) => route.isFirst);
            }
          },
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 8.0),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'Sign Out',
                  style: TextStyle(
                    color: logoutColor,
                    fontWeight: FontWeight.w800,
                    fontSize: 16,
                  ),
                ),
                const SizedBox(width: 8),
                Icon(Icons.logout_rounded, color: logoutColor, size: 20),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildCapsuleButton({
    required String title,
    required IconData icon,
    required Color bgColor,
    required Color textColor,
  }) {
    return Container(
      width: 200,
      padding: const EdgeInsets.symmetric(vertical: 10),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text(
            title,
            style: TextStyle(
              color: textColor,
              fontSize: 15,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(width: 8),
          Icon(icon, size: 18, color: textColor),
        ],
      ),
    );
  }
}
