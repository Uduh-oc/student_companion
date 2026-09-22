import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:googleapis/drive/v3.dart' as drive;
import 'package:student_companion/navigation/main_shell.dart';

import '../services/material_service.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final FirebaseAuth _auth = FirebaseAuth.instance;
  final GoogleSignIn _googleSignIn = GoogleSignIn(
    scopes: [
      'email',
      drive.DriveApi.driveFileScope,
    ]
  );

  StreamSubscription<User?>? _authSubscription;

  bool _isLoading = false;
  bool _hasPreviousSession = false;
  User? _existingUser;

  @override
  void initState() {
    super.initState();
    // 🔄 Listen to auth changes reactively so the UI updates dynamically
    // even if the user logs out and lands back here without a hard restart!
    _authSubscription = _auth.authStateChanges().listen((User? user) {
      if (mounted) {
        setState(() {
          if (user != null) {
            _hasPreviousSession = true;
            _existingUser = user;
          } else {
            _hasPreviousSession = false;
            _existingUser = null;
          }
        });
      }
    });
  }

  @override
  void dispose() {
    _authSubscription?.cancel(); // Clean up memory leaks
    super.dispose();
  }

/// 🔌 HELPER: Instantiates MaterialService using GoogleAuthClient.
  /// Automatically fetches or refreshes Google OAuth headers.
  MaterialService _createMaterialService() {
    return MaterialService(
      authenticatedClientProvider: () async {
        GoogleSignInAccount? currentUser = _googleSignIn.currentUser;

        // If account isn't loaded in memory yet, sign in silently to retrieve OAuth headers
        currentUser ??= await _googleSignIn.signInSilently();

        // Web Fix: If silent sign-in failed (common on Web reloads), trigger sign-in fallback
        currentUser ??= await _googleSignIn.signIn();

        if (currentUser == null) {
          throw Exception("Could not retrieve authenticated Google Drive account.");
        }

        //check if user granted Google Drive access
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

  Future<void> _signInWithGoogle() async {
    setState(() {
      _isLoading = true;
    });

    try {
      GoogleSignInAccount? googleUser;

      if (kIsWeb) {
        googleUser = await _googleSignIn.signInSilently() ?? await _googleSignIn.signIn();
      } else {
        googleUser = await _googleSignIn.signIn();
      }

      if (googleUser == null) {
        setState(() {
          _isLoading = false;
        });
        return;
      }

      final GoogleSignInAuthentication googleAuth = await googleUser.authentication;
      final AuthCredential credential = GoogleAuthProvider.credential(
        accessToken: googleAuth.accessToken,
        idToken: googleAuth.idToken,
      );

      await _auth.signInWithCredential(credential);

      final materialService = _createMaterialService();

      if (mounted) {
        Navigator.pushReplacement(
          context,
          MaterialPageRoute(
            builder: (context) => MainShell(materialService: materialService)
          )
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Sign-In Failed: ${e.toString()}'),
            backgroundColor: const Color(0xFFB71C1C),
            behavior: SnackBarBehavior.floating,
          ),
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

  void _navigateToDashboard() {
    if (mounted) {
      Navigator.of(context).popUntil((route) => route.isFirst);
    }
  }

  void _clearSession() async {
    setState(() {
      _isLoading = true;
    });

    try {
      await _googleSignIn.signOut();
      try {
        await _googleSignIn.disconnect();
      } catch (_) {}
      await _auth.signOut();
    } catch (e) {
      if (mounted) {
        print("Error clearing authorization session: $e");
      }
    } finally {
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final Size screenSize = MediaQuery.of(context).size;
    final bool isMobile = screenSize.width < 600;

    return Scaffold(
      backgroundColor: const Color(0xFFF1F1F1),
      body: Stack(
        children: [
          Positioned(
            top: screenSize.height * -0.05,
            right: isMobile ? screenSize.width * -0.2 : screenSize.width * 0.25,
            child: Container(
              width: isMobile ? 320 : 450,
              height: isMobile ? 320 : 450,
              decoration: const BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(
                  colors: [
                    Color(0xFFFFCC80),
                    Color(0xFFFFB74D),
                    Colors.transparent,
                  ],
                  stops: [0.1, 0.4, 0.8],
                ),
              ),
            ),
          ),
          Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 24.0, vertical: 16.0),
              child: Container(
                width: isMobile ? double.infinity : 440,
                constraints: BoxConstraints(
                  minHeight: isMobile ? screenSize.height * 0.85 : 680,
                ),
                padding: const EdgeInsets.all(32.0),
                decoration: BoxDecoration(
                  color: Colors.white.withOpacity(0.9),
                  borderRadius: BorderRadius.circular(28.0),
                  border: Border.all(color: Colors.white.withOpacity(0.6)),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withOpacity(0.04),
                      blurRadius: 24,
                      offset: const Offset(0, 8),
                    ),
                  ],
                ),
                // ... inside your LoginScreen.dart file, locate the build method and replace the top Column with this clean banner setup:

                child: Column(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Top Segment: Official Landscape University Logo Banner
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const SizedBox(height: 16),

                        // 🏫 WIDE LOGO BANNER ASSEMBLY
                        Center(
                          child: Container(
                            constraints: const BoxConstraints(maxWidth: 360), // Keeps it from touching the card edges
                            child: Image.asset(
                              'assets/images/techu_logo.png',
                              width: double.infinity,
                              fit: BoxFit.contain,
                            ),
                          ),
                        ),

                        const SizedBox(height: 48), // Generous breathing room between the logo and the app name

                        GestureDetector(
                          onTap: () {
                            setState(() {
                              _hasPreviousSession = !_hasPreviousSession;
                            });
                          },
                          child: const Text(
                            'Student\nCompanion',
                            style: TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: 42,
                              height: 1.15,
                              color: Color(0xFFC62828),
                              fontStyle: FontStyle.italic,
                            ),
                          ),
                        ),
                      ],
                    ),

                    // Bottom Segment: Interactive OAuth Anchor Options (Keep this exactly as you had it)...
                    Column(
                      children: [
                        if (_isLoading)
                          const Padding(
                            padding: EdgeInsets.only(bottom: 24.0),
                            child: Center(
                              child: CircularProgressIndicator(
                                valueColor: AlwaysStoppedAnimation<Color>(Color(0xFFFFB74D)),
                              ),
                            ),
                          )
                        else if (_hasPreviousSession) ...[
                          Padding(
                            padding: const EdgeInsets.only(bottom: 12.0),
                            child: InkWell(
                              onTap: _navigateToDashboard,
                              borderRadius: BorderRadius.circular(30.0),
                              child: Container(
                                width: double.infinity,
                                padding: const EdgeInsets.symmetric(vertical: 12.0, horizontal: 16.0),
                                decoration: BoxDecoration(
                                  color: const Color(0xFFF5B070),
                                  borderRadius: BorderRadius.circular(30.0),
                                  boxShadow: [
                                    BoxShadow(
                                      color: const Color(0xFFF5B070).withOpacity(0.3),
                                      blurRadius: 12,
                                      offset: const Offset(0, 4),
                                    ),
                                  ],
                                ),
                                child: Row(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    CircleAvatar(
                                      radius: 20,
                                      backgroundColor: Colors.white38,
                                      backgroundImage: _existingUser?.photoURL != null
                                          ? NetworkImage(_existingUser!.photoURL!)
                                          : null,
                                      child: _existingUser?.photoURL == null
                                          ? const Icon(Icons.person, color: Colors.white)
                                          : null,
                                    ),
                                    const SizedBox(width: 16),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            'Continue as ${_existingUser?.displayName ?? 'User'}',
                                            style: const TextStyle(
                                              fontWeight: FontWeight.bold,
                                              fontSize: 15,
                                              color: Colors.black87,
                                            ),
                                          ),
                                          Text(
                                            _existingUser?.email?.split('@').first ?? '000/00/0/****',
                                            style: const TextStyle(
                                              fontSize: 11,
                                              color: Colors.black54,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    const Icon(Icons.arrow_forward_ios, size: 14, color: Colors.black54),
                                    const SizedBox(width: 4),
                                  ],
                                ),
                              ),
                            ),
                          ),
                          TextButton(
                            onPressed: _clearSession,
                            child: const Text(
                              'Switch Account',
                              style: TextStyle(
                                color: Color(0xFFC62828),
                                fontWeight: FontWeight.w600,
                                fontSize: 13,
                              ),
                            ),
                          ),
                        ] else ...[
                          Padding(
                            padding: const EdgeInsets.only(bottom: 24.0),
                            child: InkWell(
                              onTap: _signInWithGoogle,
                              borderRadius: BorderRadius.circular(30.0),
                              child: Container(
                                width: double.infinity,
                                padding: const EdgeInsets.symmetric(vertical: 16.0, horizontal: 16.0),
                                decoration: BoxDecoration(
                                  color: const Color(0xFFF5B070),
                                  borderRadius: BorderRadius.circular(30.0),
                                ),
                                child: Row(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    const Icon(Icons.mail, size: 26, color: Colors.black87),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: const [
                                          Text(
                                            'Continue with Google',
                                            style: TextStyle(
                                              fontWeight: FontWeight.bold,
                                              fontSize: 15,
                                              color: Colors.black87,
                                            ),
                                          ),
                                          Text(
                                            'Sign in using your Google account',
                                            style: TextStyle(
                                              fontSize: 11,
                                              color: Colors.black54,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                          TextButton(
                            onPressed: _clearSession,
                            child: const Text(
                              'Switch Account',
                              style: TextStyle(
                                color: Color(0xFFC62828),
                                fontWeight: FontWeight.w700,
                                fontSize: 16,
                              ),
                            ),
                          ),
                        ],
                        const SizedBox(height: 16),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}