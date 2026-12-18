import 'package:flutter/material.dart';

void main() {
  runApp(const MaterialApp(
    debugShowCheckedModeBanner: false, 
    home: Scaffold(
      body: question2() 
    )
  ));
}


class question2 extends StatefulWidget{
  const question2({super.key});

  State<question2> createState() => myState();
}

class myState extends State<question2>{
  myState();
  bool isDisabled = false;
  String Message = "Initial Message";

  @override
  Widget build(BuildContext context) {
    return Material(
      child: Center(
        child: Column(
          children: [
            Text(Message),
            ElevatedButton(onPressed: isDisabled?null:() => {
              setState(() {
                Message = "Message Changed";
                isDisabled = true;
              })
            }, child: Text("Click Here"))
            ]
        )
      )
    );
  }
}

