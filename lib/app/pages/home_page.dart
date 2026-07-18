import 'package:flutter/material.dart';
import 'package:get/get.dart';
import '../controllers/home_controller.dart';
import 'webview_page.dart';

class HomePage extends StatelessWidget {
  const HomePage({super.key});


  
  @override
  Widget build(BuildContext context) {
    return  Scaffold(
        body: WebViewPage()
        
      );
   
  }
}
