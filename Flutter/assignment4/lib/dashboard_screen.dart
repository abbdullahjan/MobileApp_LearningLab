import 'package:flutter/material.dart';
import 'student_details_screen.dart';
import 'firestore_service.dart';

class DashboardScreen extends StatefulWidget {
  const DashboardScreen({super.key});

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen>
    with SingleTickerProviderStateMixin {
  // Tab controller for 3 tabs
  late TabController _tabController;

  // Which drawer item is selected
  String _selectedDrawerItem = 'Dashboard';

  // Firestore service
  final FirestoreService _firestore = FirestoreService();

  // ── Results tab ──────────────────────────────────────────────
  // Sample marks — user can't change these, just press Calculate
  final List<Map<String, dynamic>> subjects = [
    {'name': 'Programming', 'obtained': 85, 'total': 100},
    {'name': 'Database Systems', 'obtained': 78, 'total': 100},
    {'name': 'Mobile App Development', 'obtained': 92, 'total': 100},
    {'name': 'Discrete Mathematics', 'obtained': 70, 'total': 100},
    {'name': 'Computer Networks', 'obtained': 80, 'total': 100},
  ];

  String resultOutput = '';  // shown after Calculate is pressed

  void calculateResult() {
    int totalObtained = 0;
    int totalMax = 0;
    for (var s in subjects) {
      totalObtained += s['obtained'] as int;
      totalMax += s['total'] as int;
    }
    double percentage = (totalObtained / totalMax) * 100;
    String grade;
    if (percentage >= 90) {
      grade = 'A+';
    } else if (percentage >= 80) {
      grade = 'A';
    } else if (percentage >= 70) {
      grade = 'B';
    } else if (percentage >= 60) {
      grade = 'C';
    } else if (percentage >= 50) {
      grade = 'D';
    } else {
      grade = 'F';
    }
    setState(() {
      resultOutput =
          'Total: $totalObtained / $totalMax\n'
          'Percentage: ${percentage.toStringAsFixed(1)}%\n'
          'Grade: $grade';
    });
  }

  // ── Fee tab ───────────────────────────────────────────────────
  final totalFeeController = TextEditingController(text: '85000');
  final feePaidController = TextEditingController(text: '55000');
  String feeOutput = '';
  String feeError = '';
  double feePaidPercent = 0;  // for LinearProgressIndicator

  void calculateFee() {
    double? totalFee = double.tryParse(totalFeeController.text);
    double? feePaid = double.tryParse(feePaidController.text);

    // Input validation
    if (totalFee == null || feePaid == null) {
      setState(() {
        feeError = 'Please enter valid numbers';
        feeOutput = '';
      });
      return;
    }
    if (totalFee <= 0 || feePaid < 0) {
      setState(() {
        feeError = 'Values cannot be negative or zero';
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
    double paidPercent = (feePaid / totalFee) * 100;
    double remainingPercent = (remaining / totalFee) * 100;

    setState(() {
      feeError = '';
      feePaidPercent = paidPercent / 100;  // 0.0 to 1.0 for the indicator
      feeOutput =
          'Remaining Fee: Rs. ${remaining.toStringAsFixed(0)}\n'
          'Paid: ${paidPercent.toStringAsFixed(1)}%\n'
          'Remaining: ${remainingPercent.toStringAsFixed(1)}%';
    });
  }

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this);
  }

  @override
  void dispose() {
    _tabController.dispose();
    totalFeeController.dispose();
    feePaidController.dispose();
    super.dispose();
  }

  // ── Drawer ────────────────────────────────────────────────────
  Widget buildDrawer() {
    final items = ['Dashboard', 'Student Profile', 'Academic Results', 'Fee Details', 'Settings'];
    final icons = [Icons.home, Icons.person, Icons.school, Icons.payment, Icons.settings];

    return Drawer(
      child: Column(
        children: [
          // Drawer header
          Container(
            width: double.infinity,
            color: Colors.blue,
            padding: const EdgeInsets.fromLTRB(16, 40, 16, 16),
            child: const Text(
              'Student Academic Portal',
              style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold),
            ),
          ),
          // Drawer items
          for (int i = 0; i < items.length; i++)
            ListTile(
              leading: Icon(icons[i],
                  color: _selectedDrawerItem == items[i] ? Colors.blue : Colors.grey),
              title: Text(items[i]),
              selected: _selectedDrawerItem == items[i],
              selectedTileColor: Colors.blue[50],
              onTap: () {
                setState(() {
                  _selectedDrawerItem = items[i];
                });
                Navigator.pop(context); // close drawer
              },
            ),
        ],
      ),
    );
  }

  // ── Profile Tab ───────────────────────────────────────────────
  Widget buildProfileTab() {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        children: [
          // Student card
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.blue[50],
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: Colors.blue),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: const [
                Text('Name: Abdullah Jan', style: TextStyle(fontSize: 16)),
                SizedBox(height: 6),
                Text('Registration No.: SP24-BCS-142', style: TextStyle(fontSize: 16)),
                SizedBox(height: 6),
                Text('Department: Computer Science', style: TextStyle(fontSize: 16)),
                SizedBox(height: 6),
                Text('Semester: 6', style: TextStyle(fontSize: 16)),
                SizedBox(height: 6),
                Text('Email: abdullah@example.com', style: TextStyle(fontSize: 16)),
              ],
            ),
          ),
          const SizedBox(height: 20),
          // View Full Profile button — Navigator.push to StudentDetailsScreen
          ElevatedButton(
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (context) => const StudentDetailsScreen(
                    name: 'Abdullah Jan',
                    regNo: 'SP24-BCS-142',
                    semester: '6',
                  ),
                ),
              );
            },
            child: const Text('View Full Profile'),
          ),
          const SizedBox(height: 10),
          // Open Student by URI button
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.orange),
            onPressed: () {
              // Parse the URI
              final uri = Uri.parse('studentapp://student/101?name=Ali&semester=5');
              final regNo = uri.pathSegments.last;        // 101
              final name = uri.queryParameters['name']!;  // Ali
              final semester = uri.queryParameters['semester']!; // 5

              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (context) => StudentDetailsScreen(
                    name: name,
                    regNo: regNo,
                    semester: semester,
                  ),
                ),
              );
            },
            child: const Text('Open Student by URI'),
          ),
        ],
      ),
    );
  }

  // ── Results Tab ───────────────────────────────────────────────
  Widget buildResultsTab() {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        children: [
          const Text('Academic Results',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
          const SizedBox(height: 10),
          // Subjects table header
          Row(
            children: const [
              Expanded(flex: 3, child: Text('Subject', style: TextStyle(fontWeight: FontWeight.bold))),
              Expanded(child: Text('Marks', style: TextStyle(fontWeight: FontWeight.bold))),
              Expanded(child: Text('Total', style: TextStyle(fontWeight: FontWeight.bold))),
            ],
          ),
          const Divider(),
          // Subject rows
          for (var s in subjects)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Row(
                children: [
                  Expanded(flex: 3, child: Text(s['name'])),
                  Expanded(child: Text('${s['obtained']}')),
                  Expanded(child: Text('${s['total']}')),
                ],
              ),
            ),
          const SizedBox(height: 20),
          // Calculate button
          SizedBox(
            width: double.infinity,
            child: ElevatedButton(
              onPressed: () {
                calculateResult();
                // Also save to Firestore
                _firestore.saveResults(subjects);
              },
              child: const Text('Calculate Result'),
            ),
          ),
          const SizedBox(height: 10),
          // Result output
          if (resultOutput.isNotEmpty)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.green[50],
                border: Border.all(color: Colors.green),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(resultOutput,
                  style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
            ),
        ],
      ),
    );
  }

  // ── Fee Tab ───────────────────────────────────────────────────
  Widget buildFeeTab() {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        children: [
          const Text('Fee Summary',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
          const SizedBox(height: 16),
          // Total Fee input
          Row(
            children: [
              const Text('Total Semester Fee:'),
              const SizedBox(width: 10),
              Expanded(
                child: TextField(
                  controller: totalFeeController,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(border: OutlineInputBorder()),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          // Fee Paid input
          Row(
            children: [
              const Text('Fee Paid:'),
              const SizedBox(width: 10),
              Expanded(
                child: TextField(
                  controller: feePaidController,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(border: OutlineInputBorder()),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          // Calculate button
          SizedBox(
            width: double.infinity,
            child: ElevatedButton(
              onPressed: () {
                calculateFee();
                // Also save to Firestore
                _firestore.saveFee(
                  double.tryParse(totalFeeController.text) ?? 0,
                  double.tryParse(feePaidController.text) ?? 0,
                );
              },
              child: const Text('Calculate Fee'),
            ),
          ),
          const SizedBox(height: 10),
          // Error message
          if (feeError.isNotEmpty)
            Text(feeError, style: const TextStyle(color: Colors.red)),
          // Fee output
          if (feeOutput.isNotEmpty) ...[
            const SizedBox(height: 10),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.blue[50],
                border: Border.all(color: Colors.blue),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(feeOutput,
                  style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
            ),
            const SizedBox(height: 10),
            // LinearProgressIndicator for paid percentage
            const Text('Fee Paid Progress:'),
            const SizedBox(height: 6),
            LinearProgressIndicator(
              value: feePaidPercent,
              minHeight: 12,
              backgroundColor: Colors.grey[300],
              color: Colors.blue,
            ),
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
        title: Text(_selectedDrawerItem),
        backgroundColor: Colors.blue,
        bottom: TabBar(
          controller: _tabController,
          tabs: const [
            Tab(icon: Icon(Icons.person), text: 'Profile'),
            Tab(icon: Icon(Icons.school), text: 'Results'),
            Tab(icon: Icon(Icons.payment), text: 'Fee Summary'),
          ],
        ),
      ),
      drawer: buildDrawer(),
      body: TabBarView(
        controller: _tabController,
        children: [
          buildProfileTab(),
          buildResultsTab(),
          buildFeeTab(),
        ],
      ),
    );
  }
}
