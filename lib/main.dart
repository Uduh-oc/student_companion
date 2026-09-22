import 'package:flutter/material.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:student_companion/services/auth_gate.dart';
import 'firebase_options.dart';
import 'services/local_notification_service.dart';

final GlobalKey<NavigatorState> navigatorKey = GlobalKey<NavigatorState>();

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  try{
    await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
    await dotenv.load(fileName: ".env");
  } catch(e){
    debugPrint('Initialization error: $e');
  }
  

  runApp(const MyApp());
  
  await LocalNotificationService.initialize().then((_){
    LocalNotificationService.handleLaunchNotification();
  });
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'Student Companion Application',
      theme: ThemeData(
        useMaterial3: true,
        fontFamily: 'PlusJakartaSans',
        scaffoldBackgroundColor: const Color(0xFFF2EFE9),
      ),
      navigatorKey: navigatorKey,
      home: AuthGate(),
      
    );
  }
}
