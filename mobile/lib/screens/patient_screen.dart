import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'dart:convert';
import '../config/api_config.dart';
import '../services/auth_service.dart';
import 'login_screen.dart';

class PatientScreen extends StatefulWidget {
  const PatientScreen({super.key});

  @override
  State<PatientScreen> createState() => _PatientScreenState();
}

class _PatientScreenState extends State<PatientScreen> {
  List<dynamic> meds = [];
  bool isLoading = true;

  @override
  void initState() {
    super.initState();
    fetchMeds();
  }

  Future<void> fetchMeds() async {
    try {
      final headers = await AuthService.getAuthHeaders();
      final response = await http.get(
        Uri.parse('${ApiConfig.baseUrl}/patient/meds'),
        headers: headers,
      );
      if (response.statusCode == 200) {
        setState(() {
          meds = json.decode(response.body);
          isLoading = false;
        });
      } else {
        setState(() => isLoading = false);
      }
    } catch (e) {
      setState(() => isLoading = false);
    }
  }

  void _logout() async {
    await AuthService.logout();
    if (!mounted) return;
    Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => const LoginScreen()));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Patient Portal - My Meds'),
        actions: [
          IconButton(
            icon: const Icon(Icons.logout),
            onPressed: _logout,
            tooltip: 'Log out',
          ),
        ],
      ),
      body: isLoading
          ? const Center(child: CircularProgressIndicator())
          : meds.isEmpty 
              ? const Center(child: Text('No active prescriptions found.'))
              : ListView.builder(
                  padding: const EdgeInsets.all(16),
                  itemCount: meds.length,
                  itemBuilder: (context, index) {
                    final med = meds[index];
                    return Card(
                      child: ListTile(
                        leading: const Icon(Icons.local_pharmacy, color: Colors.blue),
                        title: Text(med['medicationName'] ?? ''),
                        subtitle: Text('${med['dosage']} - ${med['instructions']}\nPrescribed by: ${med['clinicianName']}'),
                        isThreeLine: true,
                        trailing: ElevatedButton(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: Colors.blueAccent,
                            foregroundColor: Colors.white,
                          ),
                          onPressed: () async {
                            try {
                              final headers = await AuthService.getAuthHeaders();
                              final res = await http.post(
                                Uri.parse('${ApiConfig.baseUrl}/patient/log-medication/${med['id']}'),
                                headers: headers,
                              );
                              if (res.statusCode == 200 && mounted) {
                                final isLate = json.decode(res.body)['isLate'];
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                    content: Text(isLate ? 'Logged successfully, but marked LATE (> 2 hrs)' : 'Medication logged on time!'),
                                    backgroundColor: isLate ? Colors.orange[800] : Colors.green[600],
                                    duration: const Duration(seconds: 4),
                                  ),
                                );
                              } else if (mounted) {
                                ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Failed to log medication.')));
                              }
                            } catch (e) {
                              if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error: $e')));
                            }
                          },
                          child: const Text('Log'),
                        ),
                      ),
                    );
                  },
                ),
    );
  }
}
