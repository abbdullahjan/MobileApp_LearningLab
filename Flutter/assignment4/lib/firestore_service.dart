import 'package:cloud_firestore/cloud_firestore.dart';

// Simple Firestore helper — all operations in one place
class FirestoreService {
  // Reference to Firestore
  final FirebaseFirestore _db = FirebaseFirestore.instance;

  // ── Student CRUD ──────────────────────────────────────────────

  // Save or update a student document (document ID = regNo)
  Future<void> saveStudent({
    required String regNo,
    required String name,
    required String department,
    required String semester,
    required String email,
  }) async {
    await _db.collection('students').doc(regNo).set({
      'name': name,
      'registrationNumber': regNo,
      'department': department,
      'semester': semester,
      'email': email,
    });
  }

  // Get a single student by registration number
  Future<Map<String, dynamic>?> getStudent(String regNo) async {
    final doc = await _db.collection('students').doc(regNo).get();
    if (doc.exists) {
      return doc.data();
    }
    return null;
  }

  // Delete a student by registration number
  Future<void> deleteStudent(String regNo) async {
    await _db.collection('students').doc(regNo).delete();
  }

  // Live stream of all students (used in the ListView)
  Stream<List<Map<String, dynamic>>> getStudentsStream() {
    return _db.collection('students').snapshots().map((snapshot) {
      return snapshot.docs.map((doc) => doc.data()).toList();
    });
  }

  // ── Results ───────────────────────────────────────────────────

  // Save results as a subcollection under student document 'SP24-BCS-142'
  Future<void> saveResults(List<Map<String, dynamic>> subjects) async {
    for (var s in subjects) {
      double percentage = (s['obtained'] / s['total']) * 100;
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

      // Store each subject as a document in the results subcollection
      await _db
          .collection('students')
          .doc('SP24-BCS-142')
          .collection('results')
          .doc(s['name'])
          .set({
        'subject': s['name'],
        'obtainedMarks': s['obtained'],
        'totalMarks': s['total'],
        'percentage': percentage,
        'grade': grade,
      });
    }
  }

  // ── Fee ───────────────────────────────────────────────────────

  // Save fee record as a subcollection under student document
  Future<void> saveFee(double totalFee, double paidFee) async {
    double remaining = totalFee - paidFee;
    String status = remaining <= 0 ? 'Paid' : 'Pending';

    await _db
        .collection('students')
        .doc('SP24-BCS-142')
        .collection('fees')
        .doc('semester6')
        .set({
      'totalFee': totalFee,
      'paidFee': paidFee,
      'remainingFee': remaining,
      'paymentStatus': status,
    });
  }
}
