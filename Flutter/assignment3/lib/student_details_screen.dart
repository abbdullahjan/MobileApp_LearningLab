import 'package:flutter/material.dart';

class StudentDetailsScreen extends StatelessWidget {
  final String name;
  final String regNo;
  final String semester;

  const StudentDetailsScreen({
    super.key,
    required this.name,
    required this.regNo,
    required this.semester,
  });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Student Details'),
        backgroundColor: Colors.indigo,
      ),
      body: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Student Record',
                style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold)),
            const SizedBox(height: 20),
            Text('Student Name: $name',
                style: const TextStyle(fontSize: 17)),
            const SizedBox(height: 8),
            Text('Registration No.: $regNo',
                style: const TextStyle(fontSize: 17)),
            const SizedBox(height: 8),
            Text('Semester: $semester',
                style: const TextStyle(fontSize: 17)),
          ],
        ),
      ),
    );
  }
}
