import 'package:flutter/material.dart';
import 'screens/login_screen.dart';
import 'services/auth_service.dart';
import 'screens/patient_screen.dart';
import 'screens/clinician_screen.dart';
import 'screens/admin_screen.dart';

void main() {
  runApp(const SynapSightApp());
}

class SynapSightApp extends StatelessWidget {
  const SynapSightApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'SynapSight',
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: Colors.deepPurple),
        useMaterial3: true,
      ),
      home: const SplashScreen(),
    );
  }
}

class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> {
  @override
  void initState() {
    super.initState();
    _checkSavedLogin();
  }

  Future<void> _checkSavedLogin() async {
    final token = await AuthService.getToken();
    final role = await AuthService.getRole();

    if (!mounted) return;

    if (token != null && role != null) {
      if (role == 'Patient') {
        Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => const PatientScreen()));
      } else if (role == 'Clinician') {
        Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => const ClinicianScreen()));
      } else if (role == 'SuperAdmin') {
        Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => const SuperAdminScreen()));
      } else {
        Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => const LoginScreen()));
      }
    } else {
      Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => const LoginScreen()));
    }
  }

  @override
  Widget build(BuildContext context) {
    return const Scaffold(
      body: Center(
        child: CircularProgressIndicator(),
      ),
    );
  }
}
