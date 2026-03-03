import 'package:flutter/material.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:http/http.dart' as http;
import 'dart:convert';
import '../config/api_config.dart';
import '../services/auth_service.dart';
import 'patient_screen.dart';
import 'clinician_screen.dart';
import 'admin_screen.dart';
import 'register_screen.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  bool _isLoading = false;
  static bool _isGoogleInit = false;
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _formKey = GlobalKey<FormState>();

  Future<void> _handleStandardSignIn() async {
    if (!_formKey.currentState!.validate()) return;
    
    setState(() => _isLoading = true);
    try {
      final response = await http.post(
        Uri.parse('${ApiConfig.baseUrl}/auth/login'),
        headers: {'Content-Type': 'application/json'},
        body: json.encode({
          'email': _emailController.text.trim(),
          'password': _passwordController.text,
        }),
      );

      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        final token = data['token'];
        final role = data['role'];
        final userId = data['userId'];

        await AuthService.saveAuthData(token, role, userId);

        if (!mounted) return;
        if (role == 'Patient') {
          Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => const PatientScreen()));
        } else if (role == 'Clinician') {
          Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => const ClinicianScreen()));
        } else if (role == 'SuperAdmin') {
          Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => const SuperAdminScreen()));
        } else {
          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Unknown role assigned.')));
        }
      } else {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Invalid Email or Password')));
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Connection Error: $e')));
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _handleGoogleSignIn() async {
    setState(() => _isLoading = true);
    
    try {
      final googleSignIn = GoogleSignIn.instance;

      if (!_isGoogleInit) {
        await googleSignIn.initialize(
          serverClientId: '1021893639868-4234u7v7h1vs52293gnt0og0v8e1ivlp.apps.googleusercontent.com',
        );
        _isGoogleInit = true;
      }

      // Force account selection for testing
      await googleSignIn.signOut();
      final GoogleSignInAccount account = await googleSignIn.authenticate();

      final GoogleSignInAuthentication auth = account.authentication;
      final String? idToken = auth.idToken;

      if (idToken == null) {
        throw Exception('Failed to get ID Token from Google.');
      }

      // Send the token to the .NET Backend
      final response = await http.post(
        Uri.parse('${ApiConfig.baseUrl}/auth/google'),
        headers: {'Content-Type': 'application/json'},
        body: json.encode({
          'idToken': idToken,
          // 'roleType' and 'clinicianKey' are omitted here, so this assumes the user already exists.
          // In a full app, if the backend returns a 400 "new_user", we would show a popup asking for their Role.
        }),
      );

      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        final token = data['token'];
        final role = data['role'];
        final userId = data['userId'];

        // Save Auth state locally
        await AuthService.saveAuthData(token, role, userId);

        // Navigate based on role
        if (!mounted) return;
        if (role == 'Patient') {
          Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => const PatientScreen()));
        } else if (role == 'Clinician') {
          Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => const ClinicianScreen()));
        } else if (role == 'SuperAdmin') {
          Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => const SuperAdminScreen()));
        } else {
          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Unknown role assigned.')));
        }
      } else if (response.statusCode == 400 && json.decode(response.body)['reason'] == 'new_user') {
        // Handle new user creation (requires Role and Clinician Key if Patient)
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Account not found. Please register first.')));
        await googleSignIn.signOut();
      } else {
         if (!mounted) return;
         ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Server Error: ${response.statusCode}')));
      }

    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Sign in failed: $e')));
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('SynapSight Login')),
      body: Center(
        child: _isLoading 
        ? const CircularProgressIndicator()
        : Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Text('Welcome to SynapSight', style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold)),
              const SizedBox(height: 10),
              const Text('Secure Medical AI Platform', style: TextStyle(fontSize: 16)),
              const SizedBox(height: 30),
              
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 40),
                child: Form(
                  key: _formKey,
                  child: Column(
                    children: [
                      TextFormField(
                        controller: _emailController,
                        decoration: const InputDecoration(labelText: 'Email', border: OutlineInputBorder()),
                        validator: (value) => value == null || value.isEmpty ? 'Required' : null,
                      ),
                      const SizedBox(height: 16),
                      TextFormField(
                        controller: _passwordController,
                        decoration: const InputDecoration(labelText: 'Password', border: OutlineInputBorder()),
                        obscureText: true,
                        validator: (value) => value == null || value.isEmpty ? 'Required' : null,
                      ),
                      const SizedBox(height: 20),
                      ElevatedButton(
                        style: ElevatedButton.styleFrom(
                          minimumSize: const Size.fromHeight(50),
                        ),
                        onPressed: _handleStandardSignIn,
                        child: const Text('Login', style: TextStyle(fontSize: 18)),
                      ),
                    ],
                  ),
                ),
              ),

              const SizedBox(height: 20),
              const Text('OR', style: TextStyle(color: Colors.grey)),
              const SizedBox(height: 20),
              
              ElevatedButton.icon(
                icon: const Icon(Icons.login),
                label: const Text('Sign in with Google', style: TextStyle(fontSize: 18)),
                style: ElevatedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
                  backgroundColor: Colors.white,
                  foregroundColor: Colors.black,
                ),
                onPressed: _handleGoogleSignIn,
              ),

              const SizedBox(height: 20),
              const Divider(indent: 40, endIndent: 40),
              const SizedBox(height: 10),

              TextButton(
                onPressed: () {
                  Navigator.push(context, MaterialPageRoute(builder: (_) => const RegisterScreen()));
                },
                child: const Text('Create a new account', style: TextStyle(fontSize: 14)),
              ),
            ],
          ),
      ),
    );
  }
}
