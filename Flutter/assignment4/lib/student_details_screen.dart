import 'package:flutter/material.dart';
import 'firestore_service.dart';

class StudentDetailsScreen extends StatefulWidget {
  // These can come from the profile card OR from URI parsing
  final String name;
  final String regNo;
  final String semester;

  const StudentDetailsScreen({
    super.key,
    this.name = 'Abdullah Jan',
    this.regNo = 'SP24-BCS-142',
    this.semester = '6',
  });

  @override
  State<StudentDetailsScreen> createState() => _StudentDetailsScreenState();
}

class _StudentDetailsScreenState extends State<StudentDetailsScreen> {
  final FirestoreService _firestore = FirestoreService();

  // Controllers for editing the student record
  late TextEditingController nameController;
  late TextEditingController regController;
  late TextEditingController deptController;
  late TextEditingController semController;
  late TextEditingController emailController;

  String message = ''; // success / error message

  @override
  void initState() {
    super.initState();
    nameController = TextEditingController(text: widget.name);
    regController = TextEditingController(text: widget.regNo);
    deptController = TextEditingController(text: 'Computer Science');
    semController = TextEditingController(text: widget.semester);
    emailController = TextEditingController(text: 'student@example.com');
  }

  @override
  void dispose() {
    nameController.dispose();
    regController.dispose();
    deptController.dispose();
    semController.dispose();
    emailController.dispose();
    super.dispose();
  }

  // Save student to Firestore
  void saveStudent() async {
    await _firestore.saveStudent(
      regNo: regController.text,
      name: nameController.text,
      department: deptController.text,
      semester: semController.text,
      email: emailController.text,
    );
    setState(() {
      message = 'Student saved successfully!';
    });
  }

  // Delete student from Firestore
  void deleteStudent() async {
    await _firestore.deleteStudent(regController.text);
    setState(() {
      message = 'Student deleted!';
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Student Details'),
        backgroundColor: Colors.blue,
        // AppBar automatically shows a back button when pushed with Navigator.push
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            const Text('Student Information',
                style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
            const SizedBox(height: 16),

            // Name field
            Row(
              children: [
                const SizedBox(width: 100, child: Text('Name:')),
                Expanded(
                  child: TextField(
                    controller: nameController,
                    decoration: const InputDecoration(border: OutlineInputBorder()),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),

            // Reg No field
            Row(
              children: [
                const SizedBox(width: 100, child: Text('Reg No:')),
                Expanded(
                  child: TextField(
                    controller: regController,
                    decoration: const InputDecoration(border: OutlineInputBorder()),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),

            // Department field
            Row(
              children: [
                const SizedBox(width: 100, child: Text('Department:')),
                Expanded(
                  child: TextField(
                    controller: deptController,
                    decoration: const InputDecoration(border: OutlineInputBorder()),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),

            // Semester field
            Row(
              children: [
                const SizedBox(width: 100, child: Text('Semester:')),
                Expanded(
                  child: TextField(
                    controller: semController,
                    decoration: const InputDecoration(border: OutlineInputBorder()),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),

            // Email field
            Row(
              children: [
                const SizedBox(width: 100, child: Text('Email:')),
                Expanded(
                  child: TextField(
                    controller: emailController,
                    decoration: const InputDecoration(border: OutlineInputBorder()),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 20),

            // Add / Save button
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: saveStudent,
                style: ElevatedButton.styleFrom(backgroundColor: Colors.green),
                child: const Text('Save to Firestore'),
              ),
            ),
            const SizedBox(height: 10),

            // Delete button
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: deleteStudent,
                style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
                child: const Text('Delete from Firestore'),
              ),
            ),
            const SizedBox(height: 10),

            // Load from Firestore button
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: () async {
                  final data = await _firestore.getStudent(regController.text);
                  if (data != null) {
                    setState(() {
                      nameController.text = data['name'] ?? '';
                      deptController.text = data['department'] ?? '';
                      semController.text = data['semester'] ?? '';
                      emailController.text = data['email'] ?? '';
                      message = 'Loaded from Firestore!';
                    });
                  } else {
                    setState(() {
                      message = 'No record found for ${regController.text}';
                    });
                  }
                },
                style: ElevatedButton.styleFrom(backgroundColor: Colors.orange),
                child: const Text('Load from Firestore'),
              ),
            ),
            const SizedBox(height: 10),

            // Success / error message
            if (message.isNotEmpty)
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                color: message.contains('!') ? Colors.green[50] : Colors.red[50],
                child: Text(
                  message,
                  style: TextStyle(
                    color: message.contains('deleted') ? Colors.red : Colors.green,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),

            const SizedBox(height: 20),

            // Firestore live list of all students
            const Text('All Students in Firestore:',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
            const SizedBox(height: 8),

            StreamBuilder(
              stream: _firestore.getStudentsStream(),
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return const CircularProgressIndicator();
                }
                if (!snapshot.hasData || snapshot.data!.isEmpty) {
                  return const Text('No students saved yet.');
                }
                final students = snapshot.data!;
                return ListView.builder(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  itemCount: students.length,
                  itemBuilder: (context, index) {
                    final s = students[index];
                    return ListTile(
                      leading: const Icon(Icons.person),
                      title: Text(s['name'] ?? ''),
                      subtitle: Text('${s['registrationNumber']} | Sem ${s['semester']}'),
                      trailing: Text(s['department'] ?? ''),
                    );
                  },
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}
