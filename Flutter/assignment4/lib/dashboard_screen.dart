import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'student_details_screen.dart';

class DashboardScreen extends StatefulWidget {
  const DashboardScreen({super.key});

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen>
    with SingleTickerProviderStateMixin {
  late TabController tabController;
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

  // load saved results from Firestore into the marks fields
  void loadResults() async {
    final snap = await FirebaseFirestore.instance
        .collection('students')
        .doc('101')
        .collection('results')
        .get();

    for (var doc in snap.docs) {
      final data = doc.data();
      int index = subjects.indexOf(data['subject'] ?? '');
      if (index != -1 && index < marksControllers.length) {
        marksControllers[index].text = '${data['obtainedMarks']}';
      }
    }
  }

  String gradeFor(double percentage) {
    if (percentage >= 90) return 'A+';
    if (percentage >= 80) return 'A';
    if (percentage >= 70) return 'B';
    if (percentage >= 60) return 'C';
    if (percentage >= 50) return 'D';
    return 'F';
  }

  // calculate from the current field values and update Firestore
  void calculateResult() async {
    int totalObtained = 0;
    int totalMax = 0;
    List<int> obtained = [];
    List<int> totals = [];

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
    for (int i = 0; i < subjects.length; i++) {
      // totals stay 100 per subject, kept simple
      totals.add(100);
      totalMax += 100;
    }

    double percentage = (totalObtained / totalMax) * 100;

    setState(() {
      resultError = '';
      resultOutput = 'Total: $totalObtained / $totalMax\n'
          'Percentage: ${percentage.toStringAsFixed(1)}%\n'
          'Grade: ${gradeFor(percentage)}';
    });

    // update each subject document in Firestore with new marks
    for (int i = 0; i < subjects.length; i++) {
      double subjectPercentage = (obtained[i] / totals[i]) * 100;
      await FirebaseFirestore.instance
          .collection('students')
          .doc('101')
          .collection('results')
          .doc(subjects[i])
          .set({
        'subject': subjects[i],
        'obtainedMarks': obtained[i],
        'totalMarks': totals[i],
        'percentage': subjectPercentage,
        'grade': gradeFor(subjectPercentage),
      });
    }
  }

  // ── Fee tab ────────────────────────────────────────────────────
  final totalFeeController = TextEditingController(text: '85000');
  final feePaidController = TextEditingController(text: '55000');
  String feeOutput = '';
  String feeError = '';
  String feeSavedInfo = '';
  double paidPercent = 0;

  // load the fee record from Firestore
  void loadFee() async {
    final doc = await FirebaseFirestore.instance
        .collection('students')
        .doc('101')
        .collection('fees')
        .doc('semester')
        .get();

    if (doc.exists) {
      final data = doc.data()!;
      setState(() {
        totalFeeController.text = '${data['totalFee'] ?? 85000}';
        feePaidController.text = '${data['paidFee'] ?? 55000}';
        // show what is actually stored in the database
        feeSavedInfo =
            'From Firestore — Remaining Fee: Rs. ${data['remainingFee'] ?? 0}\n'
            'Payment Status: ${data['paymentStatus'] ?? ''}';
      });
      applyFeeNumbers();
    }
  }

  // validate and update the fee output on screen (no Firestore write)
  void applyFeeNumbers() {
    double? totalFee = double.tryParse(totalFeeController.text);
    double? feePaid = double.tryParse(feePaidController.text);

    if (totalFee == null || feePaid == null) {
      setState(() {
        feeError = 'Please enter valid numbers';
        feeOutput = '';
      });
      return;
    }
    if (totalFee < 0 || feePaid < 0) {
      setState(() {
        feeError = 'Values cannot be negative';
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
      feeOutput = 'Remaining Fee: Rs. ${remaining.toStringAsFixed(0)}\n'
          'Paid: ${paidPercentage.toStringAsFixed(1)}%\n'
          'Remaining: ${remainingPercentage.toStringAsFixed(1)}%';
    });
  }

  // save the payment to Firestore then refresh from the database
  void calculateFee() async {
    applyFeeNumbers();
    if (feeError.isNotEmpty) return;

    double totalFee = double.parse(totalFeeController.text);
    double feePaid = double.parse(feePaidController.text);
    double remaining = totalFee - feePaid;
    String status = remaining == 0 ? 'Paid' : 'Pending';

    await FirebaseFirestore.instance
        .collection('students')
        .doc('101')
        .collection('fees')
        .doc('semester')
        .set({
      'totalFee': totalFee,
      'paidFee': feePaid,
      'remainingFee': remaining,
      'paymentStatus': status,
    });

    loadFee(); // refresh the tab with the saved database values
  }

  // load the student record from Firestore
  void loadStudent() async {
    final doc = await FirebaseFirestore.instance
        .collection('students')
        .doc('101')
        .get();
    setState(() {
      student = doc.data();
    });
  }

  // ── URI parsing + Firestore retrieval ─────────────────────────
  void openStudentByUri() async {
    final uri = Uri.parse('studentapp://student/101?name=Ali&semester=5');

    String regNo = uri.pathSegments.last; // 101
    String name = uri.queryParameters['name'] ?? '';
    String semester = uri.queryParameters['semester'] ?? '';

    // fetch the actual student record from Firestore
    final doc = await FirebaseFirestore.instance
        .collection('students')
        .doc(regNo)
        .get();

    if (doc.exists) {
      final data = doc.data()!;
      name = data['name'] ?? name;
      semester = data['semester'] ?? semester;
    }

    if (mounted) {
      await Navigator.push(
        context,
        MaterialPageRoute(
          builder: (context) => StudentDetailsScreen(
            name: name,
            regNo: regNo,
            semester: semester,
          ),
        ),
      );
    }

    loadStudent(); // refresh dashboard data when we come back
  }

  @override
  void initState() {
    super.initState();
    tabController = TabController(length: 3, vsync: this);

    // one marks field per subject, sample values as the starting point
    marksControllers = [
      TextEditingController(text: '85'),
      TextEditingController(text: '78'),
      TextEditingController(text: '92'),
      TextEditingController(text: '70'),
      TextEditingController(text: '80'),
    ];

    loadStudent();
    loadResults();
    loadFee();
  }

  @override
  void dispose() {
    tabController.dispose();
    totalFeeController.dispose();
    feePaidController.dispose();
    for (var c in marksControllers) {
      c.dispose();
    }
    super.dispose();
  }

  // ── Drawer ────────────────────────────────────────────────────
  Widget buildDrawer() {
    final items = [
      'Dashboard',
      'Student Profile',
      'Academic Results',
      'Fee Details',
      'Settings'
    ];
    final icons = [
      Icons.dashboard,
      Icons.person,
      Icons.school,
      Icons.payment,
      Icons.settings
    ];

    return Drawer(
      child: ListView(
        children: [
          const DrawerHeader(
            decoration: BoxDecoration(color: Colors.indigo),
            child: Text('Student Academic Portal',
                style: TextStyle(color: Colors.white, fontSize: 20)),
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
          const Text('Profile',
              style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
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
                    'Tap "Open Student by URI" or save a record first.')
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Name: ${student!['name'] ?? ''}',
                          style: const TextStyle(fontSize: 16)),
                      const SizedBox(height: 8),
                      Text(
                          'Registration No.: ${student!['registrationNumber'] ?? ''}',
                          style: const TextStyle(fontSize: 16)),
                      const SizedBox(height: 8),
                      Text('Department: ${student!['department'] ?? ''}',
                          style: const TextStyle(fontSize: 16)),
                      const SizedBox(height: 8),
                      Text('Semester: ${student!['semester'] ?? ''}',
                          style: const TextStyle(fontSize: 16)),
                      const SizedBox(height: 8),
                      Text('Email: ${student!['email'] ?? ''}',
                          style: const TextStyle(fontSize: 16)),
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
                      name: student?['name'] ?? '',
                      regNo: student?['registrationNumber'] ?? '101',
                      semester: student?['semester'] ?? '',
                    ),
                  ),
                );
                loadStudent(); // refresh when we come back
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
          const Text('Academic Results',
              style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
          const SizedBox(height: 20),

          // header
          const Row(
            children: [
              Expanded(flex: 3, child: Text('Subject',
                  style: TextStyle(fontWeight: FontWeight.bold))),
              Expanded(child: Text('Marks',
                  style: TextStyle(fontWeight: FontWeight.bold))),
              Expanded(child: Text('Total',
                  style: TextStyle(fontWeight: FontWeight.bold))),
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
              onPressed: calculateResult,
              child: const Text('Calculate Result'),
            ),
          ),
          const SizedBox(height: 10),

          if (resultError.isNotEmpty)
            Text(resultError, style: const TextStyle(color: Colors.red)),

          if (resultOutput.isNotEmpty)
            Text(resultOutput,
                style: const TextStyle(
                    fontSize: 16, fontWeight: FontWeight.bold)),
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
          const Text('Fee Summary',
              style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
          const SizedBox(height: 20),

          const Text('Total Semester Fee'),
          const SizedBox(height: 4),
          TextField(
            controller: totalFeeController,
            keyboardType: TextInputType.number,
            decoration: InputDecoration(
              border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(8)),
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
                  borderRadius: BorderRadius.circular(8)),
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
            Text(feeOutput,
                style: const TextStyle(
                    fontSize: 16, fontWeight: FontWeight.bold)),
            const SizedBox(height: 12),
            const Text('Fee Paid Progress:'),
            const SizedBox(height: 6),
            LinearProgressIndicator(
              value: paidPercent,
              minHeight: 12,
              color: Colors.indigo,
            ),
          ],

          // what is currently stored in the database
          if (feeSavedInfo.isNotEmpty) ...[
            const SizedBox(height: 20),
            Text(feeSavedInfo,
                style: const TextStyle(color: Colors.indigo)),
          ],
        ],
      ),
    );
  }

  // ── Build ─────────────────────────────────────────────────────
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Student Academic Portal'),
        backgroundColor: Colors.indigo,
        bottom: TabBar(
          controller: tabController,
          labelColor: Colors.white,
          unselectedLabelColor: Colors.white70,
          indicatorColor: Colors.white,
          tabs: const [
            Tab(icon: Icon(Icons.person), text: 'Profile'),
            Tab(icon: Icon(Icons.school), text: 'Results'),
            Tab(icon: Icon(Icons.payment), text: 'Fee Summary'),
          ],
        ),
      ),
      drawer: buildDrawer(),
      body: TabBarView(
        controller: tabController,
        children: [
          profileTab(),
          resultsTab(),
          feeTab(),
        ],
      ),
    );
  }
}
