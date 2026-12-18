import 'package:flutter/material.dart';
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

  // ── Results tab data ──────────────────────────────────────────
  final subjects = [
    {'name': 'Programming', 'obtained': 85, 'total': 100},
    {'name': 'Database Systems', 'obtained': 78, 'total': 100},
    {'name': 'Mobile App Development', 'obtained': 92, 'total': 100},
    {'name': 'Discrete Mathematics', 'obtained': 70, 'total': 100},
    {'name': 'Computer Networks', 'obtained': 80, 'total': 100},
  ];

  String resultOutput = '';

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
      resultOutput = 'Total: $totalObtained / $totalMax\n'
          'Percentage: ${percentage.toStringAsFixed(1)}%\n'
          'Grade: $grade';
    });
  }

  // ── Fee tab data ──────────────────────────────────────────────
  final totalFeeController = TextEditingController(text: '85000');
  final feePaidController = TextEditingController(text: '55000');
  String feeOutput = '';
  String feeError = '';
  double paidPercent = 0;

  void calculateFee() {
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

  // ── URI parsing ──────────────────────────────────────────────
  void openStudentByUri() {
    final uri = Uri.parse('studentapp://student/101?name=Ali&semester=5');

    String regNo = uri.pathSegments.last;              // 101
    String name = uri.queryParameters['name'] ?? '';   // Ali
    String semester = uri.queryParameters['semester'] ?? ''; // 5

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
  }

  @override
  void initState() {
    super.initState();
    tabController = TabController(length: 3, vsync: this);
  }

  @override
  void dispose() {
    tabController.dispose();
    totalFeeController.dispose();
    feePaidController.dispose();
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

  // ── Profile Tab ───────────────────────────────────────────────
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
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: const [
                Text('Name: Abdullah Jan', style: TextStyle(fontSize: 16)),
                SizedBox(height: 8),
                Text('Registration No.: SP24-BCS-142',
                    style: TextStyle(fontSize: 16)),
                SizedBox(height: 8),
                Text('Department: Computer Science',
                    style: TextStyle(fontSize: 16)),
                SizedBox(height: 8),
                Text('Semester: 6', style: TextStyle(fontSize: 16)),
                SizedBox(height: 8),
                Text('Email: abdullah@example.com',
                    style: TextStyle(fontSize: 16)),
              ],
            ),
          ),
          const SizedBox(height: 20),

          SizedBox(
            width: double.infinity,
            child: ElevatedButton(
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

  // ── Results Tab ───────────────────────────────────────────────
  Widget resultsTab() {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Academic Results',
              style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
          const SizedBox(height: 20),

          // Table header
          Container(
            padding: const EdgeInsets.symmetric(vertical: 8),
            decoration: const BoxDecoration(
                border: Border(bottom: BorderSide(color: Colors.grey))),
            child: const Row(
              children: [
                Expanded(flex: 3, child: Text('Subject',
                    style: TextStyle(fontWeight: FontWeight.bold))),
                Expanded(child: Text('Marks',
                    style: TextStyle(fontWeight: FontWeight.bold))),
                Expanded(child: Text('Total',
                    style: TextStyle(fontWeight: FontWeight.bold))),
              ],
            ),
          ),
          // Subject rows
          for (var s in subjects)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Row(
                children: [
                  Expanded(flex: 3, child: Text(s['name'] as String)),
                  Expanded(child: Text('${s['obtained']}')),
                  Expanded(child: Text('${s['total']}')),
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
          if (resultOutput.isNotEmpty)
            Text(resultOutput,
                style: const TextStyle(
                    fontSize: 16, fontWeight: FontWeight.bold)),
        ],
      ),
    );
  }

  // ── Fee Tab ───────────────────────────────────────────────────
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
