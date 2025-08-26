import 'package:flutter/material.dart';
import 'package:google_mlkit_pose_detection_test/camera_screen.dart';

void main() {
  runApp(const MainApp());
}

class MainApp extends StatelessWidget {
  const MainApp({super.key});

  @override
  Widget build(BuildContext context) {
    return const MaterialApp(home: CameraScreen());
  }
}
