import 'package:flutter/material.dart';
import 'package:firebase_core/firebase_core.dart';
import 'dashboard_screen.dart';
import 'student_details_screen.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp();
  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Student Academic Portal',
      debugShowCheckedModeBanner: false,
      // Named routes for screen navigation
      initialRoute: '/',
      routes: {
        '/': (context) => const DashboardScreen(),
        '/studentDetails': (context) => const StudentDetailsScreen(),
      },
    );
  }
}
