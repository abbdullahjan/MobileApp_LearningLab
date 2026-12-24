import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

class StudentDetailsScreen extends StatefulWidget {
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
  State<StudentDetailsScreen> createState() => _StudentDetailsScreenState();
}

class _StudentDetailsScreenState extends State<StudentDetailsScreen> {
  late TextEditingController nameController;
  late TextEditingController regController;
  late TextEditingController deptController;
  late TextEditingController semController;
  late TextEditingController emailController;
  final totalFeeController = TextEditingController(text: '85000');
  final paidFeeController = TextEditingController(text: '55000');
  String message = '';
  bool isError = false;
  List<Map<String, dynamic>> students = [];

  @override
  void initState() {
    super.initState();
    nameController = TextEditingController(text: widget.name);
    regController = TextEditingController(text: widget.regNo);
    deptController = TextEditingController();
    semController = TextEditingController(text: widget.semester);
    emailController = TextEditingController();
    loadStudent();
    loadStudents();
  }

  @override
  void dispose() {
    nameController.dispose();
    regController.dispose();
    deptController.dispose();
    semController.dispose();
    emailController.dispose();
    totalFeeController.dispose();
    paidFeeController.dispose();
    super.dispose();
  }

  void showMessage(String text, bool error) {
    if (!mounted) return;
    setState(() {
      message = text;
      isError = error;
    });
  }

  // View: fetch this student's record from Firestore
  void loadStudent() async {
    try {
      final doc = await FirebaseFirestore.instance
          .collection('students')
          .doc(regController.text)
          .get();

      if (doc.exists) {
        final data = doc.data()!;
        if (!mounted) return;
        setState(() {
          nameController.text = '${data['name'] ?? ''}';
          deptController.text = '${data['department'] ?? ''}';
          semController.text = '${data['semester'] ?? ''}';
          emailController.text = '${data['email'] ?? ''}';
          totalFeeController.text = '${data['totalFee'] ?? 85000}';
          paidFeeController.text = '${data['paidFee'] ?? 55000}';
        });
        showMessage('Record loaded from Firestore', false);
      } else {
        showMessage('No record found in Firestore', true);
      }
    } catch (e) {
      showMessage('Error: could not reach Firestore', true);
    }
  }

  // Add / Edit: save or update the student record
  void saveStudent() async {
    if (nameController.text.trim().isEmpty ||
        regController.text.trim().isEmpty) {
      showMessage('Name and Reg No. are required', true);
      return;
    }

    double? totalFee = double.tryParse(totalFeeController.text);
    double? paidFee = double.tryParse(paidFeeController.text);
    if (totalFee == null ||
        paidFee == null ||
        !totalFee.isFinite ||
        !paidFee.isFinite ||
        totalFee <= 0 ||
        paidFee < 0 ||
        paidFee > totalFee) {
      showMessage(
        'Enter a positive total fee and a paid amount between 0 and the total fee',
        true,
      );
      return;
    }
    double remainingFee = totalFee - paidFee;

    try {
      await FirebaseFirestore.instance
          .collection('students')
          .doc(regController.text.trim())
          .set({
            'name': nameController.text.trim(),
            'registrationNumber': regController.text.trim(),
            'department': deptController.text.trim(),
            'semester': semController.text.trim(),
            'email': emailController.text.trim(),
            'totalFee': totalFee,
            'paidFee': paidFee,
            'remainingFee': remainingFee,
            'paymentStatus': remainingFee == 0 ? 'Paid' : 'Pending',
          });
      showMessage('Student saved to Firestore', false);
      loadStudents();
    } catch (e) {
      showMessage('Error: could not save to Firestore', true);
    }
  }

  // Add: clear the form for a new student
  void addNewStudent() {
    setState(() {
      nameController.clear();
      regController.clear();
      deptController.clear();
      semController.clear();
      emailController.clear();
      totalFeeController.text = '85000';
      paidFeeController.text = '55000';
      message = '';
    });
  }

  // Delete: remove the student record
  void deleteStudent() async {
    if (regController.text.isEmpty) {
      showMessage('Enter a Reg No. to delete', true);
      return;
    }

    try {
      await FirebaseFirestore.instance
          .collection('students')
          .doc(regController.text.trim())
          .delete();
      showMessage('Student deleted from Firestore', false);
      loadStudents();
    } catch (e) {
      showMessage('Error: could not delete from Firestore', true);
    }
  }

  // Read the collection again after a change, as in the course guide.
  void loadStudents() async {
    try {
      final snapshot = await FirebaseFirestore.instance
          .collection('students')
          .get();
      if (!mounted) return;
      List<Map<String, dynamic>> loadedStudents = [];
      for (var doc in snapshot.docs) {
        Map<String, dynamic> data = doc.data();
        data['registrationNumber'] = data['registrationNumber'] ?? doc.id;
        loadedStudents.add(data);
      }
      setState(() {
        students = loadedStudents;
      });
    } catch (e) {
      showMessage('Error: could not load students', true);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Student Details'),
        backgroundColor: Colors.indigo,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Student Record',
              style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 20),

            const Text('Name'),
            const SizedBox(height: 4),
            TextField(
              controller: nameController,
              decoration: InputDecoration(
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
            ),
            const SizedBox(height: 12),

            const Text('Registration No.'),
            const SizedBox(height: 4),
            TextField(
              controller: regController,
              decoration: InputDecoration(
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
            ),
            const SizedBox(height: 12),

            const Text('Department'),
            const SizedBox(height: 4),
            TextField(
              controller: deptController,
              decoration: InputDecoration(
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
            ),
            const SizedBox(height: 12),

            const Text('Semester'),
            const SizedBox(height: 4),
            TextField(
              controller: semController,
              decoration: InputDecoration(
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
            ),
            const SizedBox(height: 12),

            const Text('Email'),
            const SizedBox(height: 4),
            TextField(
              controller: emailController,
              decoration: InputDecoration(
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
            ),
            const SizedBox(height: 12),
            const Text('Total Semester Fee'),
            TextField(
              controller: totalFeeController,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(border: OutlineInputBorder()),
            ),
            const SizedBox(height: 12),
            const Text('Fee Paid'),
            TextField(
              controller: paidFeeController,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(border: OutlineInputBorder()),
            ),
            const SizedBox(height: 20),

            if (message.isNotEmpty)
              Text(
                message,
                style: TextStyle(color: isError ? Colors.red : Colors.green),
              ),

            const SizedBox(height: 8),

            // Add / Edit / Delete / View buttons
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: saveStudent,
                child: const Text('Save Student (Add / Edit)'),
              ),
            ),
            const SizedBox(height: 10),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: loadStudent,
                child: const Text('View from Firestore'),
              ),
            ),
            const SizedBox(height: 10),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: addNewStudent,
                child: const Text('Add New Student'),
              ),
            ),
            const SizedBox(height: 10),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: deleteStudent,
                style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
                child: const Text('Delete Student'),
              ),
            ),

            const SizedBox(height: 30),
            const Text(
              'All Students in Firestore',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 10),

            if (students.isEmpty) const Text('No students saved yet'),
            ListView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: students.length,
              itemBuilder: (context, index) {
                final s = students[index];
                return ListTile(
                  leading: const Icon(Icons.person),
                  title: Text('${s['name'] ?? ''}'),
                  subtitle: Text(
                    '${s['registrationNumber'] ?? ''} | Sem ${s['semester'] ?? ''}\nFee: Rs. ${s['paidFee'] ?? 0} / ${s['totalFee'] ?? 0}',
                  ),
                  onTap: () {
                    regController.text = '${s['registrationNumber'] ?? ''}';
                    loadStudent();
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
