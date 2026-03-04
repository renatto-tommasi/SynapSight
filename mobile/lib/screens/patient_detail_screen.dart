import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'dart:convert';
import 'package:camera/camera.dart';
import '../config/api_config.dart';
import '../services/auth_service.dart';
import 'cognitive_test_screen.dart';

class PatientDetailScreen extends StatefulWidget {
  final int patientId;
  final String patientName;

  const PatientDetailScreen({super.key, required this.patientId, required this.patientName});

  @override
  State<PatientDetailScreen> createState() => _PatientDetailScreenState();
}

class _PatientDetailScreenState extends State<PatientDetailScreen> {
  Map<String, dynamic>? patientDetails;
  bool isLoading = true;

  @override
  void initState() {
    super.initState();
    fetchDetails();
  }

  Future<void> fetchDetails() async {
    try {
      final headers = await AuthService.getAuthHeaders();
      final response = await http.get(
        Uri.parse('${ApiConfig.baseUrl}/clinician/patient/${widget.patientId}'),
        headers: headers,
      );
      if (response.statusCode == 200) {
        setState(() {
          patientDetails = json.decode(response.body);
          isLoading = false;
        });
      } else {
        setState(() => isLoading = false);
      }
    } catch (e) {
      setState(() => isLoading = false);
    }
  }

  Future<void> _showAddPrescriptionDialog() async {
    final medController = TextEditingController();
    final doseController = TextEditingController();
    final instController = TextEditingController();
    bool isSubmitting = false;

    await showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              title: const Text('Add Prescription'),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TextField(
                      controller: medController,
                      decoration: const InputDecoration(labelText: 'Medication Name'),
                    ),
                    TextField(
                      controller: doseController,
                      decoration: const InputDecoration(labelText: 'Dosage (e.g. 50mg)'),
                    ),
                    TextField(
                      controller: instController,
                      decoration: const InputDecoration(labelText: 'Instructions (e.g. Take twice daily)'),
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: isSubmitting ? null : () => Navigator.pop(ctx),
                  child: const Text('Cancel'),
                ),
                ElevatedButton(
                  onPressed: isSubmitting
                      ? null
                      : () async {
                          if (medController.text.isEmpty || doseController.text.isEmpty || instController.text.isEmpty) {
                            ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Please fill all fields')));
                            return;
                          }

                          setDialogState(() => isSubmitting = true);

                          try {
                            final headers = await AuthService.getAuthHeaders();
                            headers['Content-Type'] = 'application/json';
                            
                            final body = json.encode({
                              'medicationName': medController.text,
                              'dosage': doseController.text,
                              'instructions': instController.text,
                            });

                            final response = await http.post(
                              Uri.parse('${ApiConfig.baseUrl}/clinician/patient/${widget.patientId}/prescription'),
                              headers: headers,
                              body: body,
                            );

                            if (response.statusCode == 200) {
                              if (context.mounted) {
                                Navigator.pop(ctx);
                                ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Prescription added!')));
                                setState(() => isLoading = true);
                                fetchDetails();
                              }
                            } else {
                              if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Failed. Status code: ${response.statusCode}')));
                            }
                          } catch (e) {
                            if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error: $e')));
                          } finally {
                            if (context.mounted) setDialogState(() => isSubmitting = false);
                          }
                        },
                  child: isSubmitting ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)) : const Text('Save'),
                ),
              ],
            );
          },
        );
      },
    );
  }

  String _formatTime(String isoTime) {
    try {
      final time = DateTime.parse(isoTime).toLocal();
      return '${time.year}-${time.month.toString().padLeft(2, '0')}-${time.day.toString().padLeft(2, '0')} ${time.hour.toString().padLeft(2, '0')}:${time.minute.toString().padLeft(2, '0')}';
    } catch (_) {
      return isoTime;
    }
  }

  @override
  Widget build(BuildContext context) {
    if (isLoading) {
      return Scaffold(
        appBar: AppBar(title: Text(widget.patientName)),
        body: const Center(child: CircularProgressIndicator()),
      );
    }

    if (patientDetails == null) {
      return Scaffold(
        appBar: AppBar(title: Text(widget.patientName)),
        body: const Center(child: Text('Failed to load patient details.')),
      );
    }

    final prescriptions = (patientDetails!['prescriptions'] as List<dynamic>?) ?? [];
    final cognitiveTests = (patientDetails!['cognitiveTests'] as List<dynamic>?) ?? [];

    return Scaffold(
      appBar: AppBar(
        title: Text(patientDetails!['fullName'] ?? 'Patient Details'),
        actions: [
          IconButton(
            icon: const Icon(Icons.psychology),
            tooltip: 'Cognitive Test',
            onPressed: () async {
              final cameras = await availableCameras();
              if (mounted) {
                final result = await Navigator.push(context, MaterialPageRoute(builder: (_) => CognitiveTestScreen(patientId: widget.patientId, cameras: cameras)));
                if (result == true && mounted) {
                  setState(() => isLoading = true);
                  fetchDetails();
                }
              }
            },
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const Text('Decrypted Private Details', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
          const SizedBox(height: 10),
          Card(
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            elevation: 3,
            child: Padding(
              padding: const EdgeInsets.all(16.0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Email: ${patientDetails!['email']}', style: const TextStyle(fontSize: 16)),
                  const SizedBox(height: 8),
                  Text('Date of Birth: ${patientDetails!['dateOfBirth']}', style: const TextStyle(fontSize: 16)),
                  const SizedBox(height: 8),
                  Text('Medical History: ${patientDetails!['medicalHistorySummary']}', style: const TextStyle(fontSize: 16)),
                ],
              ),
            ),
          ),
          const SizedBox(height: 24),
          const Text('Active Prescriptions & Logs', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
          const SizedBox(height: 10),
          if (prescriptions.isEmpty)
            const Text('No active prescriptions.', style: TextStyle(fontStyle: FontStyle.italic))
          else
            ...prescriptions.map((px) {
              final logs = px['logs'] as List<dynamic>;
              return Card(
                margin: const EdgeInsets.only(bottom: 12),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                elevation: 2,
                child: ExpansionTile(
                  leading: const Icon(Icons.medication, color: Colors.blue),
                  title: Text(px['medicationName'], style: const TextStyle(fontWeight: FontWeight.bold)),
                  subtitle: Text('${px['dosage']} - ${px['instructions']}'),
                  children: [
                    if (logs.isEmpty)
                      const Padding(
                        padding: EdgeInsets.all(16),
                        child: Text('No medication logs yet.'),
                      )
                    else
                      ...logs.map((log) {
                        final isLate = log['isLate'] == true;
                        return ListTile(
                          leading: Icon(
                            isLate ? Icons.warning : Icons.check_circle, 
                            color: isLate ? Colors.orange : Colors.green
                          ),
                          title: Text(_formatTime(log['timeTaken'])),
                          subtitle: Text(isLate ? 'Taken Late (> 2 hours)' : 'Taken on time'),
                        );
                      }),
                  ],
                ),
              );
            }),
            
          const SizedBox(height: 24),
          const Text('Cognitive Tests (SDST)', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
          const SizedBox(height: 10),
          if (cognitiveTests.isEmpty)
            const Text('No cognitive tests recorded.', style: TextStyle(fontStyle: FontStyle.italic))
          else
            ...cognitiveTests.map((test) {
              return Card(
                margin: const EdgeInsets.only(bottom: 12),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                elevation: 2,
                child: Padding(
                  padding: const EdgeInsets.all(16.0),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Test on ${_formatTime(test['timestamp'] ?? test['createdAt'] ?? '')}', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                      const SizedBox(height: 8),
                      Text('Score: ${test['correctCount']} / ${test['totalAttempted']} (${test['accuracy']}%)'),
                      Text('Avg Response: ${test['avgResponseMs']}ms'),
                      const Divider(),
                      const Text('Clinical Biomarkers:', style: TextStyle(fontWeight: FontWeight.bold)),
                      Text('Blink Rate (EAR): ${(test['avgEar'] as num?)?.toStringAsFixed(3) ?? 'N/A'}'),
                      Text('Head Tremor (Composite): ${(test['compositeTremor'] as num?)?.toStringAsFixed(3) ?? 'N/A'}'),
                      Text('Pitch Jitter: ${(test['pitchTremor'] as num?)?.toStringAsFixed(3) ?? 'N/A'} | Yaw Jitter: ${(test['yawTremor'] as num?)?.toStringAsFixed(3) ?? 'N/A'}'),
                    ],
                  ),
                ),
              );
            }),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _showAddPrescriptionDialog,
        icon: const Icon(Icons.add),
        label: const Text('Add Rx'),
        backgroundColor: Colors.blue,
      ),
    );
  }
}
