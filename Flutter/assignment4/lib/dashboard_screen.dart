import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

import 'student_details_screen.dart';

class DashboardScreen extends StatefulWidget {
  const DashboardScreen({super.key});

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  int selectedDrawerItem = 0;

  // student record loaded from Firestore
  Map<String, dynamic>? student;

  // ── Results tab ────────────────────────────────────────────────
  // sample subjects required by the assignment
  final subjects = [
    'Programming',
    'Database Systems',
    'Mobile App Development',
    'Discrete Mathematics',
    'Computer Networks',
  ];

  // one marks controller per subject (editable, synced with Firestore)
  List<TextEditingController> marksControllers = [];

  String resultOutput = '';
  String resultError = '';
  String selectedResultId = '';
  String selectedResultName = '';
  bool loadingResults = true;

  // Fee fields
  final totalFeeController = TextEditingController(text: '85000');
  final feePaidController = TextEditingController(text: '55000');
  String feeOutput = '';
  String feeError = '';
  double paidPercent = 0;
  List<Map<String, dynamic>> feeStudents = [];
  String selectedFeeId = '';
  String selectedFeeName = '';

  // Firestore methods
  // Add the example student and marks once, without replacing saved records.
  void prepareExampleStudent() async {
    try {
      final database = FirebaseFirestore.instance;
      final setup = await database.collection('appSettings').doc('setup').get();
      if (!setup.exists) {
        final studentRef = database.collection('students').doc('101');
        final exampleStudent = await studentRef.get();
        if (!exampleStudent.exists) {
          await studentRef.set({
            'name': 'Ali',
            'registrationNumber': '101',
            'department': 'Computer Science',
            'semester': '5',
            'email': '',
            'totalFee': 85000,
            'paidFee': 55000,
            'remainingFee': 30000,
            'paymentStatus': 'Pending',
          });
        }
        final sampleMarks = [85, 78, 92, 70, 80];
        for (int i = 0; i < subjects.length; i++) {
          final result = studentRef.collection('results').doc(subjects[i]);
          final existing = await result.get();
          if (!existing.exists) {
            double percentage = sampleMarks[i].toDouble();
            await result.set({
              'subject': subjects[i],
              'obtainedMarks': sampleMarks[i],
              'totalMarks': 100,
              'percentage': percentage,
              'grade': getGrade(percentage),
            });
          }
        }
        await database.collection('appSettings').doc('setup').set({
          'exampleCreated': true,
        });
      }
      if (!mounted) return;
      loadDashboardStudent();
      loadStudentsForFees();
    } catch (e) {
      if (mounted) {
        setState(
          () => resultError = 'Could not set up example results in Firestore',
        );
      }
    }
  }

  // load the student record from Firestore
  void loadDashboardStudent() async {
    try {
      final doc = await FirebaseFirestore.instance
          .collection('students')
          .doc('101')
          .get();
      if (mounted)
        setState(() {
          student = doc.data();
        });
    } catch (e) {
      if (mounted)
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Could not load student from Firestore'),
          ),
        );
    }
  }

  void loadStudentResults() async {
    String studentId = selectedResultId;
    setState(() {
      loadingResults = true;
      resultOutput = '';
      resultError = '';
    });
    for (var controller in marksControllers) {
      controller.clear();
    }
    try {
      final snap = await FirebaseFirestore.instance
          .collection('students')
          .doc(studentId)
          .collection('results')
          .get();

      if (!mounted || studentId != selectedResultId) return;
      setState(() => loadingResults = false);
      for (var doc in snap.docs) {
        final data = doc.data();
        int index = subjects.indexOf(data['subject'] ?? '');
        if (index != -1 && index < marksControllers.length) {
          marksControllers[index].text = '${data['obtainedMarks']}';
        }
      }
    } catch (e) {
      if (mounted && studentId == selectedResultId) {
        setState(() {
          loadingResults = false;
          resultError = 'Could not load results from Firestore';
        });
      }
    }
  }

  // Load students and their fee fields from the students collection.
  void loadStudentsForFees() async {
    try {
      final snapshot = await FirebaseFirestore.instance
          .collection('students')
          .get();
      if (!mounted) return;
      List<Map<String, dynamic>> list = [];
      for (var doc in snapshot.docs) {
        Map<String, dynamic> data = doc.data();
        data['id'] = doc.id;
        list.add(data);
      }
      setState(() {
        feeStudents = list;
      });
      bool resultStudentFound = false;
      for (var item in list) {
        if (item['id'] == selectedResultId) {
          resultStudentFound = true;
          selectedResultName = '${item['name'] ?? ''}';
          break;
        }
      }
      if (!resultStudentFound) {
        if (list.isEmpty) {
          setState(() {
            selectedResultId = '';
            selectedResultName = '';
            loadingResults = false;
            resultOutput = '';
          });
          for (var controller in marksControllers) {
            controller.clear();
          }
        } else {
          Map<String, dynamic> chosen = list.first;
          for (var item in list) {
            if (item['id'] == '101') chosen = item;
          }
          setState(() {
            selectedResultId = '${chosen['id']}';
            selectedResultName = '${chosen['name'] ?? ''}';
          });
          loadStudentResults();
        }
      }
      if (selectedFeeId.isNotEmpty) {
        bool found = false;
        for (var item in list) {
          if (item['id'] == selectedFeeId) {
            selectStudentForFee(item);
            found = true;
            break;
          }
        }
        if (!found) {
          setState(() {
            selectedFeeId = '';
            selectedFeeName = '';
            feeOutput = '';
          });
        }
      }
    } catch (e) {
      if (mounted)
        setState(() => feeError = 'Could not load students from Firestore');
    }
  }

  void saveResults(List<int> obtained) async {
    String studentId = selectedResultId;
    try {
      for (int i = 0; i < subjects.length; i++) {
        double subjectPercentage = obtained[i].toDouble();
        await FirebaseFirestore.instance
            .collection('students')
            .doc(studentId)
            .collection('results')
            .doc(subjects[i])
            .set({
              'subject': subjects[i],
              'obtainedMarks': obtained[i],
              'totalMarks': 100,
              'percentage': subjectPercentage,
              'grade': getGrade(subjectPercentage),
            });
      }
      if (mounted && studentId == selectedResultId) {
        setState(() => resultOutput += '\nResults saved to Firestore');
      }
    } catch (e) {
      if (mounted)
        setState(() => resultError = 'Could not save all results to Firestore');
    }
  }

  void saveStudentFee(
    double totalFee,
    double feePaid,
    double remaining,
    String status,
  ) async {
    try {
      await FirebaseFirestore.instance
          .collection('students')
          .doc(selectedFeeId)
          .update({
            'totalFee': totalFee,
            'paidFee': feePaid,
            'remainingFee': remaining,
            'paymentStatus': status,
          });
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('Fee saved')));
        loadStudentsForFees();
      }
    } catch (e) {
      if (mounted) setState(() => feeError = 'Could not save fee to Firestore');
    }
  }

  // Calculations and screen actions
  String getGrade(double percentage) {
    if (percentage >= 90) return 'A+';
    if (percentage >= 80) return 'A';
    if (percentage >= 70) return 'B';
    if (percentage >= 60) return 'C';
    if (percentage >= 50) return 'D';
    return 'F';
  }

  // calculate from the current field values and update Firestore
  void calculateResult() {
    if (selectedResultId.isEmpty || loadingResults) {
      setState(
        () => resultError = 'Select a student and wait for marks to load',
      );
      return;
    }
    int totalObtained = 0;
    int totalMax = 0;
    List<int> obtained = [];

    for (var controller in marksControllers) {
      int? marks = int.tryParse(controller.text);
      if (marks == null || marks < 0 || marks > 100) {
        setState(() {
          resultError = 'Enter valid marks between 0 and 100';
          resultOutput = '';
        });
        return;
      }
      obtained.add(marks);
      totalObtained += marks;
    }
    totalMax = subjects.length * 100;

    double percentage = (totalObtained / totalMax) * 100;

    setState(() {
      resultError = '';
      resultOutput =
          'Total: $totalObtained / $totalMax\n'
          'Percentage: ${percentage.toStringAsFixed(1)}%\n'
          'Grade: ${getGrade(percentage)}';
    });

    saveResults(obtained);
  }

  void selectStudentForFee(Map<String, dynamic> data) {
    setState(() {
      selectedFeeId = '${data['id']}';
      selectedFeeName = '${data['name'] ?? ''}';
      totalFeeController.text = '${data['totalFee'] ?? 85000}';
      feePaidController.text = '${data['paidFee'] ?? 55000}';
    });
    showFeeCalculation();
  }

  // validate and update the fee output on screen (no Firestore write)
  void showFeeCalculation() {
    double? totalFee = double.tryParse(totalFeeController.text);
    double? feePaid = double.tryParse(feePaidController.text);

    if (totalFee == null || feePaid == null) {
      setState(() {
        feeError = 'Please enter valid numbers';
        feeOutput = '';
      });
      return;
    }
    if (!totalFee.isFinite ||
        !feePaid.isFinite ||
        totalFee <= 0 ||
        feePaid < 0) {
      setState(() {
        feeError = 'Total fee must be greater than zero and paid fee cannot be negative';
        feeOutput = '';
      });
      return;
    }
    if (feePaid > totalFee) {
      setState(() {
        feeError = 'Fee Paid cannot be greater than Total Fee';
        feeOutput = '';
      });
      return;
    }

    double remaining = totalFee - feePaid;
    double paidPercentage = (feePaid / totalFee) * 100;
    double remainingPercentage = (remaining / totalFee) * 100;

    setState(() {
      feeError = '';
      paidPercent = paidPercentage / 100;
      feeOutput =
          'Remaining Fee: Rs. ${remaining.toStringAsFixed(0)}\n'
          'Paid: ${paidPercentage.toStringAsFixed(1)}%\n'
          'Remaining: ${remainingPercentage.toStringAsFixed(1)}%\n'
          'Payment Status: ${remaining == 0 ? 'Paid' : 'Pending'}';
    });
  }

  // save the payment to Firestore then refresh from the database
  void calculateFee() async {
    showFeeCalculation();
    if (feeError.isNotEmpty) return;

    double totalFee = double.parse(totalFeeController.text);
    double feePaid = double.parse(feePaidController.text);
    double remaining = totalFee - feePaid;
    String status = remaining == 0 ? 'Paid' : 'Pending';

    if (selectedFeeId.isEmpty) {
      setState(() => feeError = 'Select a student first');
      return;
    }
    saveStudentFee(totalFee, feePaid, remaining, status);
  }

  // ── URI parsing + Firestore retrieval ─────────────────────────
  void openStudentByUri() async {
    final uri = Uri.parse('studentapp://student/101?name=Ali&semester=5');

    String regNo = uri.pathSegments.last; // 101
    String name = uri.queryParameters['name'] ?? '';
    String semester = uri.queryParameters['semester'] ?? '';

    // StudentDetailsScreen reads the matching document from Firestore.
    if (!mounted) return;
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) =>
            StudentDetailsScreen(name: name, regNo: regNo, semester: semester),
      ),
    );
    loadDashboardStudent();
    loadStudentsForFees();
  }

  @override
  void initState() {
    super.initState();
    // one marks field per subject, sample values as the starting point
    marksControllers = [
      TextEditingController(text: '85'),
      TextEditingController(text: '78'),
      TextEditingController(text: '92'),
      TextEditingController(text: '70'),
      TextEditingController(text: '80'),
    ];

    prepareExampleStudent();
  }

  @override
  void dispose() {
    totalFeeController.dispose();
    feePaidController.dispose();
    for (var c in marksControllers) {
      c.dispose();
    }
    super.dispose();
  }

  Widget buildDrawer() {
    final items = [
      'Dashboard',
      'Student Profile',
      'Academic Results',
      'Fee Details',
      'Settings',
    ];
    final icons = [
      Icons.dashboard,
      Icons.person,
      Icons.school,
      Icons.payment,
      Icons.settings,
    ];

    return Drawer(
      child: ListView(
        children: [
          const DrawerHeader(
            decoration: BoxDecoration(color: Colors.indigo),
            child: Text(
              'Student Academic Portal',
              style: TextStyle(color: Colors.white, fontSize: 20),
            ),
          ),
          for (int i = 0; i < items.length; i++)
            ListTile(
              leading: Icon(icons[i]),
              title: Text(items[i]),
              selected: selectedDrawerItem == i,
              onTap: () {
                setState(() {
                  selectedDrawerItem = i;
                });
                Navigator.pop(context);
              },
            ),
        ],
      ),
    );
  }

  // ── Profile Tab (student card from Firestore) ─────────────────
  Widget profileTab() {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Profile',
            style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 20),

          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              border: Border.all(color: Colors.indigo),
              borderRadius: BorderRadius.circular(8),
            ),
            child: student == null
                ? const Text(
                    'No student record found in Firestore.\n'
                    'Tap "Open Student by URI" or save a record first.',
                  )
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Name: ${student!['name'] ?? ''}',
                        style: const TextStyle(fontSize: 16),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'Registration No.: ${student!['registrationNumber'] ?? ''}',
                        style: const TextStyle(fontSize: 16),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'Department: ${student!['department'] ?? ''}',
                        style: const TextStyle(fontSize: 16),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'Semester: ${student!['semester'] ?? ''}',
                        style: const TextStyle(fontSize: 16),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'Email: ${student!['email'] ?? ''}',
                        style: const TextStyle(fontSize: 16),
                      ),
                    ],
                  ),
          ),
          const SizedBox(height: 20),

          SizedBox(
            width: double.infinity,
            child: ElevatedButton(
              onPressed: () async {
                await Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (context) => StudentDetailsScreen(
                      name: '${student?['name'] ?? ''}',
                      regNo: '${student?['registrationNumber'] ?? '101'}',
                      semester: '${student?['semester'] ?? ''}',
                    ),
                  ),
                );
                loadDashboardStudent(); // refresh when we come back
                loadStudentsForFees();
              },
              child: const Text('View Full Profile'),
            ),
          ),
          const SizedBox(height: 10),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton(
              onPressed: openStudentByUri,
              style: ElevatedButton.styleFrom(backgroundColor: Colors.orange),
              child: const Text('Open Student by URI'),
            ),
          ),
        ],
      ),
    );
  }

  // ── Results Tab (editable marks synced with Firestore) ────────
  Widget resultsTab() {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Academic Results',
            style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 12),
          const Text('Select a student:'),
          if (feeStudents.isEmpty) const Text('No students available.'),
          for (var item in feeStudents)
            ListTile(
              leading: const Icon(Icons.person),
              title: Text('${item['name'] ?? ''}'),
              subtitle: Text('Registration No.: ${item['id']}'),
              selected: selectedResultId == item['id'],
              onTap: () {
                setState(() {
                  selectedResultId = '${item['id']}';
                  selectedResultName = '${item['name'] ?? ''}';
                });
                loadStudentResults();
              },
            ),
          if (selectedResultId.isNotEmpty)
            Text(
              'Marks for: $selectedResultName ($selectedResultId)',
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
          if (loadingResults) const Text('Loading marks...'),
          const SizedBox(height: 20),

          // header
          const Row(
            children: [
              Expanded(
                flex: 3,
                child: Text(
                  'Subject',
                  style: TextStyle(fontWeight: FontWeight.bold),
                ),
              ),
              Expanded(
                child: Text(
                  'Marks',
                  style: TextStyle(fontWeight: FontWeight.bold),
                ),
              ),
              Expanded(
                child: Text(
                  'Total',
                  style: TextStyle(fontWeight: FontWeight.bold),
                ),
              ),
            ],
          ),
          const Divider(),

          // editable marks row per subject
          for (int i = 0; i < subjects.length; i++)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Row(
                children: [
                  Expanded(flex: 3, child: Text(subjects[i])),
                  Expanded(
                    child: TextField(
                      controller: marksControllers[i],
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(isDense: true),
                    ),
                  ),
                  const Expanded(child: Text('100')),
                ],
              ),
            ),

          const SizedBox(height: 20),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton(
              onPressed: loadingResults ? null : calculateResult,
              child: const Text('Calculate Result'),
            ),
          ),
          const SizedBox(height: 10),

          if (resultError.isNotEmpty)
            Text(resultError, style: const TextStyle(color: Colors.red)),

          if (resultOutput.isNotEmpty)
            Text(
              resultOutput,
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
            ),
        ],
      ),
    );
  }

  // ── Fee Tab (loads and saves through Firestore) ───────────────
  Widget feeTab() {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Fee Summary',
            style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 12),
          const Text('Select a student:'),
          if (feeStudents.isEmpty)
            const Text('No students saved yet. Add one in Student Details.'),
          for (var item in feeStudents)
            ListTile(
              leading: const Icon(Icons.person),
              title: Text('${item['name'] ?? ''}'),
              subtitle: Text('Registration No.: ${item['id']}'),
              selected: selectedFeeId == item['id'],
              onTap: () => selectStudentForFee(item),
            ),
          if (selectedFeeId.isNotEmpty)
            Text(
              'Fee for: $selectedFeeName ($selectedFeeId)',
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
          const SizedBox(height: 20),

          if (selectedFeeId.isNotEmpty) ...[
            const Text('Total Semester Fee'),
            const SizedBox(height: 4),
            TextField(
              controller: totalFeeController,
              keyboardType: TextInputType.number,
              decoration: InputDecoration(
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
            ),
            const SizedBox(height: 12),

            const Text('Fee Paid'),
            const SizedBox(height: 4),
            TextField(
              controller: feePaidController,
              keyboardType: TextInputType.number,
              decoration: InputDecoration(
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
            ),
            const SizedBox(height: 20),

            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: calculateFee,
                child: const Text('Calculate Fee'),
              ),
            ),
            const SizedBox(height: 10),

            if (feeError.isNotEmpty)
              Text(feeError, style: const TextStyle(color: Colors.red)),

            if (feeOutput.isNotEmpty) ...[
              Text(
                feeOutput,
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 12),
              const Text('Fee Paid Progress:'),
              const SizedBox(height: 6),
              LinearProgressIndicator(
                value: paidPercent,
                minHeight: 12,
                color: Colors.indigo,
              ),
            ],
          ],
        ],
      ),
    );
  }

  // ── Build ─────────────────────────────────────────────────────
  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 3,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Student Academic Portal'),
          backgroundColor: Colors.indigo,
          bottom: selectedDrawerItem == 0
              ? const TabBar(
                  labelColor: Colors.white,
                  unselectedLabelColor: Colors.white70,
                  indicatorColor: Colors.white,
                  tabs: [
                    Tab(icon: Icon(Icons.person), text: 'Profile'),
                    Tab(icon: Icon(Icons.school), text: 'Results'),
                    Tab(icon: Icon(Icons.payment), text: 'Fee Summary'),
                  ],
                )
              : null,
        ),
        drawer: buildDrawer(),
        body: selectedSection(),
      ),
    );
  }

  // The drawer shows a section directly; Dashboard shows all three tabs.
  Widget selectedSection() {
    if (selectedDrawerItem == 1) return profileTab();
    if (selectedDrawerItem == 2) return resultsTab();
    if (selectedDrawerItem == 3) return feeTab();
    if (selectedDrawerItem == 4) return const Center(child: Text('Settings'));
    return TabBarView(children: [profileTab(), resultsTab(), feeTab()]);
  }
}
