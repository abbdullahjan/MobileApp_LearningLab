import 'package:flutter/material.dart';

void main() {
  runApp(const MaterialApp(
    debugShowCheckedModeBanner: false, 
    home: Scaffold(
      body: question3() 
    )
  ));
}


class question3 extends StatefulWidget{
  const question3({super.key});

  State<question3> createState() => myState();
}

class myState extends State<question3>{
  myState();

  String name = "";
  String email = "";
  TextEditingController controller1 = TextEditingController();
  TextEditingController controller2 = TextEditingController();

  @override
  Widget build(BuildContext context) {
    return Material(
      child: Center(
        child: Column(
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
              Text("Enter Your Name: "),
              SizedBox(
                width: 200,
                child: TextField(controller: controller1))
            ]
            ),

            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
              Text("Enter Your Email: "),
              SizedBox(
                width: 200,
                child: TextField(controller: controller2))
            ]
            ),


            ElevatedButton(onPressed: () => {
              setState(() {
                name = controller1.text;
                email = controller2.text;

                if(email == "" && name == ""){
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text("Email and Name are Missing"))
                  );
                }else if(email == "" ){
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text("Email Missing"))
                  );
                }else if(name == "" ){
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text("Name Missing"))
                  );
                }

              })
            }, child: Text("Click Here")),

            Text(name),
            Text(email),
            
            
            ]
        )
      )
    );
  }
}

