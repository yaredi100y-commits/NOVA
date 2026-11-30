import 'package:flutter/material.dart';

void main() {
  runApp(const WinnaDiagnosticApp());
}

class WinnaDiagnosticApp extends StatelessWidget {
  const WinnaDiagnosticApp({super.key});

  @override
  Widget build(BuildContext context) {
    return const MaterialApp(
      debugShowCheckedModeBanner: false,
      home: Scaffold(
        backgroundColor: Color(0xFF0B1020),
        body: SafeArea(
          child: Center(
            child: Text(
              'WINNA DIAGNOSTIC OK',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: Colors.white,
                fontSize: 24,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
