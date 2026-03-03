import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'dart:convert';
import 'package:flutter/services.dart';
import '../config/api_config.dart';
import '../services/auth_service.dart';
import 'login_screen.dart';
import 'patient_detail_screen.dart';

class ClinicianScreen extends StatefulWidget {
  const ClinicianScreen({super.key});

  @override
  State<ClinicianScreen> createState() => _ClinicianScreenState();
}

class _ClinicianScreenState extends State<ClinicianScreen> {
  List<dynamic> patients = [];
  List<dynamic> pendingKeys = [];
  bool isLoading = true;

  @override
  void initState() {
    super.initState();
    fetchData();
  }

  Future<void> fetchData() async {
    try {
      final headers = await AuthService.getAuthHeaders();
      final patRes = await http.get(Uri.parse('${ApiConfig.baseUrl}/clinician/patients'), headers: headers);
      final keyRes = await http.get(Uri.parse('${ApiConfig.baseUrl}/clinician/pending-keys'), headers: headers);

      if (patRes.statusCode == 200 && keyRes.statusCode == 200) {
        setState(() {
          patients = json.decode(patRes.body);
          pendingKeys = json.decode(keyRes.body);
          isLoading = false;
        });
      } else {
        setState(() => isLoading = false);
      }
    } catch (e) {
      if (mounted) setState(() => isLoading = false);
    }
  }

  Future<void> _deleteKey(String key) async {
    bool? confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete Pending Key?'),
        content: const Text('Are you sure you want to permanently delete this unused patient key?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: TextButton.styleFrom(foregroundColor: Colors.red),
            child: const Text('Delete'),
          ),
        ],
      ),
    );

    if (confirm != true || !mounted) return;

    try {
      final headers = await AuthService.getAuthHeaders();
      final res = await http.delete(Uri.parse('${ApiConfig.baseUrl}/clinician/pending-key/$key'), headers: headers);
      if (res.statusCode == 200 && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Key deleted.')));
        fetchData(); // Refresh list
      } else if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Failed to delete key.')));
      }
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error: $e')));
    }
  }

  Future<void> _deletePatient(int id, String name) async {
    bool? confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('WARNING: Permanently Delete Patient?'),
        content: Text('Are you absolutely sure you want to completely erase "$name" from the system? This will cascade and delete all their Prescriptions, Medication Logs, encrypted history, and User Account permanently. This action cannot be undone.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: TextButton.styleFrom(foregroundColor: Colors.red),
            child: const Text('DELETE FOREVER'),
          ),
        ],
      ),
    );

    if (confirm != true || !mounted) return;

    try {
      final headers = await AuthService.getAuthHeaders();
      final res = await http.delete(Uri.parse('${ApiConfig.baseUrl}/clinician/patient/$id'), headers: headers);
      if (res.statusCode == 200 && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Patient completely deleted.')));
        fetchData(); // Refresh list
      } else if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Failed to delete patient.')));
      }
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error: $e')));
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
        title: const Text('Clinician Dashboard - Patients'),
        actions: [
          IconButton(
            icon: const Icon(Icons.logout),
            onPressed: _logout,
            tooltip: 'Log out',
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton(
        tooltip: 'Generate Patient Key',
        onPressed: () async {
          try {
            final headers = await AuthService.getAuthHeaders();
            final res = await http.post(
              Uri.parse('${ApiConfig.baseUrl}/clinician/generate-patient-key'),
              headers: headers,
            );
            if (res.statusCode == 200 && mounted) {
              final key = json.decode(res.body)['patientKey'];
              showDialog(
                context: context,
                builder: (_) => AlertDialog(
                  title: const Text('New Patient Key'),
                  content: Text('Give this exact key to your new patient to link them to your account:\n\n$key'),
                  actions: [
                    TextButton(
                        onPressed: () {
                          Navigator.pop(context);
                          fetchData();
                        },
                        child: const Text('Close'))
                  ],
                ),
              );
            } else if (mounted) {
              ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Failed to generate key')));
            }
          } catch (e) {
            if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error: $e')));
          }
        },
        child: const Icon(Icons.key),
      ),
      body: isLoading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                const Text('Pending Patient Keys', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
                const SizedBox(height: 10),
                if (pendingKeys.isEmpty)
                  const Text('No pending keys.', style: TextStyle(fontStyle: FontStyle.italic))
                else
                  ...pendingKeys.map((k) => Card(
                        child: ListTile(
                          leading: const Icon(Icons.key, color: Colors.amber),
                          title: Text(k['keyValue']),
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              IconButton(
                                icon: const Icon(Icons.copy),
                                onPressed: () {
                                  Clipboard.setData(ClipboardData(text: k['keyValue']));
                                  ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Key copied to clipboard!')));
                                },
                              ),
                              IconButton(
                                icon: const Icon(Icons.delete, color: Colors.red),
                                onPressed: () => _deleteKey(k['keyValue']),
                              ),
                            ],
                          ),
                        ),
                      )),
                const SizedBox(height: 30),
                const Text('Assigned Patients', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
                const SizedBox(height: 10),
                if (patients.isEmpty)
                  const Text('No assigned patients.', style: TextStyle(fontStyle: FontStyle.italic))
                else
                  ...patients.map((p) => Card(
                        child: ListTile(
                          leading: CircleAvatar(child: Text(p['fullName']?.substring(0, 1) ?? '?')),
                          title: Text(p['fullName'] ?? ''),
                          subtitle: Text('DOB: ${p['dateOfBirth']} - Active Rxs: ${p['activePrescriptionsCount']}'),
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              IconButton(
                                icon: const Icon(Icons.delete_forever, color: Colors.red),
                                onPressed: () => _deletePatient(p['id'], p['fullName']),
                              ),
                              const Icon(Icons.arrow_forward_ios),
                            ],
                          ),
                          onTap: () {
                            Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) => PatientDetailScreen(
                                  patientId: p['id'],
                                  patientName: p['fullName'],
                                ),
                              ),
                            );
                          },
                        ),
                      )),
              ],
            ),
    );
  }
}
