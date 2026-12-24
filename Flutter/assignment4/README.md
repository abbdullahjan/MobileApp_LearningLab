# Student Academic Portal

Run `flutter pub get` and `flutter run` using the existing Firebase configuration. Firestore must allow this app to read and write the `students` collection.

The drawer opens the profile, results, fee, and settings sections. The dashboard uses DefaultTabController, TabBar and TabBarView, following the guide. The drawer uses a selected index and setState to show each section. View Full Profile opens Student Details with Navigator.push; the AppBar returns to the dashboard.

In Student Details, enter a name and registration number and use Save Student to add or edit a record. View reads a record by registration number, Add New clears the fields, and Delete removes the student document. Tap a student in the list to load it. Student documents use the registration number as their Firestore ID. Enter total fee and paid fee on the same student form; these values are saved in the student document. Deleting a student document does not delete its results subcollection.

On first run the app creates the example student 101 and the five sample results if they do not already exist. Existing records are not overwritten. A setup document remembers that initialization is complete. In Academic Results, select a student to enter and save marks for each subject; each subject is saved in that student’s results subcollection. In Fee Summary, select a student by name to view their fee. Calculate Fee validates and updates the fee fields on that student document. Calculate Result validates and saves the marks, percentage and grade for each subject. Both calculate the displayed values from the inputs.

Open Student by URI parses `studentapp://student/101?name=Ali&semester=5` with Uri.parse and passes its path and query values to Student Details. Student Details reads the actual record from Firestore; if it does not exist, the query values remain as sample input and the app shows a message. This is an in-app demonstration, not a platform app link.

For submission, take screenshots of the dashboard, drawer, three tabs, both calculations, and the URI-opened student screen while running the app. Create student 101 first if the database is empty.
