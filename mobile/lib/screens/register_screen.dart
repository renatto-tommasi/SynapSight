import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'dart:convert';
import '../config/api_config.dart';

class RegisterScreen extends StatefulWidget {
  const RegisterScreen({super.key});

  @override
  State<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends State<RegisterScreen> {
  final _formKey = GlobalKey<FormState>();
  
  String email = '';
  String fullName = '';
  String password = '';
  String roleType = 'Patient';
  
  // Patient fields
  String clinicianKey = '';
  String dateOfBirth = '';
  
  // Clinician fields
  String specialty = '';
  String licenseNumber = '';

  bool isLoading = false;

  Future<void> _register() async {
    if (!_formKey.currentState!.validate()) return;
    _formKey.currentState!.save();

    setState(() => isLoading = true);

    try {
      final response = await http.post(
        Uri.parse('${ApiConfig.baseUrl}/auth/register'),
        headers: {'Content-Type': 'application/json'},
        body: json.encode({
          'email': email,
          'fullName': fullName,
          'password': password,
          'roleType': roleType,
          'clinicianKey': clinicianKey.isEmpty ? null : clinicianKey,
          'dateOfBirth': dateOfBirth.isEmpty ? null : dateOfBirth,
          'specialty': specialty.isEmpty ? null : specialty,
          'licenseNumber': licenseNumber.isEmpty ? null : licenseNumber,
        }),
      );

      setState(() => isLoading = false);

      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        String message = data['message'] ?? 'Registration successful!';
        if (roleType == 'Patient') {
          message += '\nYour new ID is ${data['patientId']}';
        } else {
          message += '\nYour new ID is ${data['clinicianId']}';
        }
        
        showDialog(
          context: context,
          builder: (ctx) => AlertDialog(
            title: const Text('Success'),
            content: Text(message),
            actions: [
              TextButton(
                onPressed: () {
                  Navigator.pop(ctx); // Close dialog
                  Navigator.pop(context); // Go back to login
                },
                child: const Text('OK'),
              )
            ],
          ),
        );
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error: ${response.body}')),
        );
      }
    } catch (e) {
      setState(() => isLoading = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Network error: $e')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Create Account')),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16.0),
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              DropdownButtonFormField<String>(
                value: roleType,
                decoration: const InputDecoration(labelText: 'I am a...'),
                items: const [
                  DropdownMenuItem(value: 'Patient', child: Text('Patient')),
                  DropdownMenuItem(value: 'Clinician', child: Text('Clinician')),
                ],
                onChanged: (val) {
                  setState(() {
                    roleType = val!;
                  });
                },
              ),
              const SizedBox(height: 16),
              TextFormField(
                decoration: const InputDecoration(labelText: 'Full Name'),
                validator: (val) => val == null || val.isEmpty ? 'Required' : null,
                onSaved: (val) => fullName = val!,
              ),
              TextFormField(
                decoration: const InputDecoration(labelText: 'Email Address'),
                keyboardType: TextInputType.emailAddress,
                validator: (val) => val == null || val.isEmpty ? 'Required' : null,
                onSaved: (val) => email = val!,
              ),
              TextFormField(
                decoration: const InputDecoration(labelText: 'Password'),
                obscureText: true,
                validator: (val) => val == null || val.isEmpty ? 'Required' : null,
                onSaved: (val) => password = val!,
              ),
              
              if (roleType == 'Patient') ...[
                const SizedBox(height: 20),
                const Text('Patient Details', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                const SizedBox(height: 8),
                TextFormField(
                  decoration: const InputDecoration(
                    labelText: 'Doctor\'s Private Key (Required)',
                    helperText: 'Your doctor must provide this to encrypted your data.',
                  ),
                  validator: (val) => val == null || val.isEmpty ? 'Doctor Key is required' : null,
                  onSaved: (val) => clinicianKey = val!,
                ),
                TextFormField(
                  decoration: const InputDecoration(labelText: 'Date of Birth (YYYY-MM-DD)'),
                  onSaved: (val) => dateOfBirth = val ?? '',
                ),
              ] else ...[
                const SizedBox(height: 20),
                const Text('Clinician Details', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                const SizedBox(height: 8),
                TextFormField(
                  decoration: const InputDecoration(labelText: 'Medical Specialty'),
                  onSaved: (val) => specialty = val ?? '',
                ),
                TextFormField(
                  decoration: const InputDecoration(labelText: 'Medical License Number'),
                  onSaved: (val) => licenseNumber = val ?? '',
                ),
              ],
              
              const SizedBox(height: 32),
              isLoading 
                ? const Center(child: CircularProgressIndicator())
                : ElevatedButton(
                    onPressed: _register,
                    style: ElevatedButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 16)),
                    child: const Text('Register Account', style: TextStyle(fontSize: 18)),
                  ),
            ],
          ),
        ),
      ),
    );
  }
}
