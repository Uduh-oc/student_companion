import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:googleapis/drive/v3.dart' as drive;
import 'package:student_companion/navigation/main_shell.dart';
import 'package:student_companion/screens/login_screen.dart';
import 'package:student_companion/screens/onboarding_screen.dart';
import 'package:student_companion/services/material_service.dart';
import 'package:student_companion/services/notification_service.dart';
import 'package:provider/provider.dart';

class AuthGate extends StatelessWidget {
  AuthGate({super.key});

  // 🔑 Google SignIn instance configured with Drive scope
  final GoogleSignIn _googleSignIn = GoogleSignIn(
    scopes: [
      drive.DriveApi.driveFileScope,
    ],
  );

  /// 🔌 HELPER: Instantiates MaterialService using GoogleAuthClient.
  /// Automatically fetches or refreshes Google OAuth headers silently.
  MaterialService _createMaterialService() {
    return MaterialService(
      authenticatedClientProvider: () async {
        GoogleSignInAccount? currentUser = _googleSignIn.currentUser;
        // If account isn't loaded in memory yet, sign in silently to retrieve OAuth headers
        currentUser ??= await _googleSignIn.signInSilently();

        if (currentUser == null) {
          throw Exception("Could not retrieve authenticated Google Drive account.");
        }

        // If you had a canAccessScopes() or requestScopes() check here, 
        // restrict it to web only using `if (kIsWeb)`:
        if(kIsWeb) {
          final hasScope = await _googleSignIn.canAccessScopes([
            drive.DriveApi.driveFileScope
          ]);
          if(!hasScope) {
            await _googleSignIn.requestScopes([
              drive.DriveApi.driveFileScope
            ]);
          }
        }

        final Map<String, String> authHeaders = await currentUser.authHeaders;
        return GoogleAuthClient(authHeaders);
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<User?>(
      stream: FirebaseAuth.instance.authStateChanges(),
      builder: (context, authSnapshot) {
        // 1. If firebase is still initializing, show a clean loading state
        if (authSnapshot.connectionState == ConnectionState.waiting) {
          return const Scaffold(
            body: Center(
              child: CircularProgressIndicator(
                valueColor: AlwaysStoppedAnimation<Color>(Color(0xFF222426)),
              ),
            ),
          );
        }

        // 2. If user isn't logged in, send to login screen
        if (!authSnapshot.hasData || authSnapshot.data == null) {
          return const LoginScreen();
        }

        // 3. User is Authenticated, Now check if returning user from Firestore
        final String uid = authSnapshot.data!.uid;
        return FutureBuilder<DocumentSnapshot>(
          future: FirebaseFirestore.instance.collection('users').doc(uid).get(),
          builder: (context, dbSnapshot) {
            // Show a silent loader while fetching user's profile document record
            if (dbSnapshot.connectionState == ConnectionState.waiting) {
              return const Scaffold(
                body: Center(
                  child: CircularProgressIndicator(
                    valueColor: AlwaysStoppedAnimation<Color>(Color(0xFF222426)),
                  ),
                ),
              );
            }

            // If document exists and 'isOnboarded' is true
            if (dbSnapshot.hasData && dbSnapshot.data!.exists) {
              final data = dbSnapshot.data!.data() as Map<String, dynamic>?;
              if (data != null && data['isOnboarded'] == true) {

                //Trigger daily notifications generation in backgtound
                WidgetsBinding.instance.addPostFrameCallback((_){
                  NotificationService().runDailyNotificationRefresh().catchError((error){
                    if(kDebugMode){
                      print('Daily notification refresh error: $error');
                    }
                  });
                });

                //instantiate the material service
                final materialService = _createMaterialService();

                // ✅ Returning user: Pass initialized MaterialService into MainShell
              return Provider<MaterialService>.value(
                  value: materialService,
                  child: MainShell(
                    materialService: materialService,
                  )
                );
              }
            }

            // Default fallback: Document doesn't exist or flag is false -> Onboarding
            return const OnboardingScreen();
          },
        );
      },
    );
  }
}