import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'dart:convert';
import '../config/api_config.dart';
import '../services/auth_service.dart';
import 'login_screen.dart';
import 'package:camera/camera.dart';
import 'face_landmark_screen.dart';

class SuperAdminScreen extends StatefulWidget {
  const SuperAdminScreen({super.key});

  @override
  State<SuperAdminScreen> createState() => _SuperAdminScreenState();
}

class _SuperAdminScreenState extends State<SuperAdminScreen> {
  Map<String, dynamic> metrics = {};
  List<dynamic> allClinicians = [];
  bool isLoading = true;

  @override
  void initState() {
    super.initState();
    fetchData();
  }

  Future<void> fetchData() async {
    setState(() => isLoading = true);
    try {
      final headers = await AuthService.getAuthHeaders();
      final metricsRes = await http.get(
        Uri.parse('${ApiConfig.baseUrl}/admin/metrics'),
        headers: headers,
      );
      final allRes = await http.get(
        Uri.parse('${ApiConfig.baseUrl}/admin/all-clinicians'),
        headers: headers,
      );
      
      if (metricsRes.statusCode == 200 && allRes.statusCode == 200) {
        setState(() {
          metrics = json.decode(metricsRes.body);
          allClinicians = json.decode(allRes.body);
          isLoading = false;
        });
      } else {
        setState(() => isLoading = false);
      }
    } catch (e) {
      setState(() => isLoading = false);
    }
  }

  Future<void> approveClinician(int clinicianId) async {
    try {
      final headers = await AuthService.getAuthHeaders();
      final response = await http.post(
        Uri.parse('${ApiConfig.baseUrl}/admin/approve-clinician/$clinicianId'),
        headers: headers,
      );
      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Approved! Key: ${data['clinicianKey']}')),
        );
        fetchData(); // Refresh lists
      } else {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Failed to approve')));
      }
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error: $e')));
    }
  }

  void _logout() async {
    await AuthService.logout();
    if (!mounted) return;
    Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => const LoginScreen()));
  }

  @override
  Widget build(BuildContext context) {
    var pendingList = allClinicians.where((c) => c['isApprovedByAdmin'] == false).toList();
    var activeList = allClinicians.where((c) => c['isApprovedByAdmin'] == true).toList();

    return Scaffold(
      appBar: AppBar(
        title: const Text('SuperAdmin Dashboard'),
        actions: [
          IconButton(
            icon: const Icon(Icons.face),
            onPressed: () async { // Made onPressed async
              final cameras = await availableCameras(); // Fetch available cameras
              if (mounted) {
                Navigator.push(context, MaterialPageRoute(builder: (_) => FaceLandmarkScreen(cameras: cameras))); // Pass cameras
              }
            },
            tooltip: 'Face Landmarks',
          ),
          IconButton(
            icon: const Icon(Icons.logout),
            onPressed: _logout,
            tooltip: 'Log out',
          ),
        ],
      ),
      body: isLoading 
        ? const Center(child: CircularProgressIndicator())
        : ListView(
            padding: const EdgeInsets.all(16.0),
            children: [
              const Text('Live System Overview', style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
              const SizedBox(height: 10),
              Card(child: ListTile(title: const Text('Total Clinicians'), trailing: Text('${metrics['totalClinicians'] ?? 0}', style: const TextStyle(fontWeight: FontWeight.bold)))),
              Card(child: ListTile(title: const Text('Pending Approvals'), trailing: Text('${metrics['pendingClinicians'] ?? 0}', style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.red)))),
              Card(child: ListTile(title: const Text('Total Patients'), trailing: Text('${metrics['totalPatients'] ?? 0}', style: const TextStyle(fontWeight: FontWeight.bold)))),
              Card(child: ListTile(title: const Text('Active Prescriptions'), trailing: Text('${metrics['activePrescriptions'] ?? 0}', style: const TextStyle(fontWeight: FontWeight.bold)))),
              
              const SizedBox(height: 30),
              const Text('Pending Clinician Approvals', style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
              const Divider(),
              if (pendingList.isEmpty)
                const Padding(
                  padding: EdgeInsets.all(16.0),
                  child: Text('No clinicians waiting for approval.', style: TextStyle(fontStyle: FontStyle.italic)),
                )
              else
                ...pendingList.map((c) => Card(
                  child: ListTile(
                    leading: const Icon(Icons.person_add, color: Colors.orange),
                    title: Text('${c['fullName']} (${c['specialty']})'),
                    subtitle: Text('License: ${c['licenseNumber']}\nEmail: ${c['email']}'),
                    isThreeLine: true,
                    trailing: ElevatedButton(
                      style: ElevatedButton.styleFrom(backgroundColor: Colors.green, foregroundColor: Colors.white),
                      onPressed: () => approveClinician(c['id']),
                      child: const Text('Approve'),
                    ),
                  ),
                )).toList(),

              const SizedBox(height: 30),
              const Text('Active Clinicians', style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
              const Divider(),
              if (activeList.isEmpty)
                const Padding(
                  padding: EdgeInsets.all(16.0),
                  child: Text('No active clinicians.', style: TextStyle(fontStyle: FontStyle.italic)),
                )
              else
                ...activeList.map((c) => Card(
                  child: ListTile(
                    leading: const Icon(Icons.local_hospital, color: Colors.green),
                    title: Text('${c['fullName']} (${c['specialty']})'),
                    subtitle: Text('License: ${c['licenseNumber']}\nEmail: ${c['email']}'),
                    isThreeLine: true,
                  ),
                )).toList(),
            ],
          ),
    );
  }
}
