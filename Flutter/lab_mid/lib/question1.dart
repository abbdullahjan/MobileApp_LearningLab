void main() {
  Map<String, String> students = {
  "Std1": "3.4",
  "Std2": "3.1",
  "Std3": "3.2",
  };

//add
  students["std4"] = "4";
  
  
  students["Std1"] = "4";

  students["Std2"] = "3.9";

  students.remove("Std1");

  print("Students and their grades:");

  students.forEach((name, grade) {
    print("$name: $grade");
  });
}