import 'package:camera/camera.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:google_mlkit_pose_detection/google_mlkit_pose_detection.dart';

class CameraScreen extends StatefulWidget {
  const CameraScreen({super.key});

  @override
  State<CameraScreen> createState() => _CameraScreenState();
}

class _CameraScreenState extends State<CameraScreen> {
  late List<CameraDescription> cameras;
  CameraController? _controller;

  bool _isRecording = false;
  bool _isProcessing = false;

  double _screenWidth = 0.0;
  double _cameraRatio = 1.0;

  List<Offset> _landmarks = []; // 현재 프레임의 랜드마크 좌표들

  PoseDetector? poseDetector;

  @override
  void initState() {
    super.initState();

    _asyncInitState();
  }

  Future<void> _asyncInitState() async {
    cameras = await availableCameras();
    await _initializeCamera();
    _initPoseDetector();

    setState(() {});
  }

  void _initPoseDetector() {
    final options = PoseDetectorOptions();
    poseDetector = PoseDetector(options: options);
  }

  Future<void> _initializeCamera() async {
    if (cameras.isNotEmpty) {
      CameraDescription selectedCamera;

      try {
        selectedCamera = cameras.firstWhere(
          (camera) => camera.lensDirection == CameraLensDirection.front,
          orElse: () => cameras.first,
        );
      } catch (e) {
        selectedCamera = cameras.first;
      }
      _controller = CameraController(
        selectedCamera,
        ResolutionPreset.low,
        enableAudio: false,
      );

      await _controller!.initialize();

      _screenWidth = MediaQuery.of(context).size.width;
    }
  }

  /// 촬영 시작/중단 토글 버튼 핸들러
  void _toggleRecording() {
    setState(() {
      _isRecording = !_isRecording;
    });

    if (_isRecording) {
      _startImageStream(); // 촬영 시작
    } else {
      _stopImageStream(); // 촬영 중단
      _clearAllLandmarks();
    }
  }

  void _startImageStream() {
    if (_controller != null && _controller!.value.isInitialized) {
      _controller!.startImageStream((CameraImage image) {
        if (!_isProcessing && _isRecording) {
          _processImage(image);
        }
      });
    }
  }

  void _stopImageStream() {
    _controller?.stopImageStream();
  }

  Future<void> _processImage(CameraImage image) async {
    final inputImage = InputImage.fromBytes(
      bytes: _cameraImageToBytes(image),
      metadata: InputImageMetadata(
        size: Size(image.width.toDouble(), image.height.toDouble()),
        rotation: InputImageRotation.rotation0deg, // used only in Android
        format: InputImageFormat.bgra8888, // used only in iOS
        bytesPerRow: image.planes.first.bytesPerRow, // used only in iOS
      ),
    );

    _cameraRatio = image.height.toDouble() / image.width.toDouble();

    if (_isProcessing || poseDetector == null) return;

    setState(() {
      _isProcessing = true;
    });

    try {
      final List<Pose> poses = await poseDetector!.processImage(inputImage);

      for (Pose pose in poses) {
        // to access all landmarks

        _landmarks = pose.landmarks.values.map((landmark) {
          return Offset(
            landmark.x * _screenWidth / image.width,
            landmark.y * (_screenWidth * _cameraRatio) / image.height,
          );
        }).toList();

        // to access specific landmarks
        // final landmark = pose.landmarks[PoseLandmarkType.nose];
      }
    } catch (e) {
      debugPrint("Mediapipe inference failed: $e");
    } finally {
      setState(() {
        _isProcessing = false;
      });
    }
  }

  Uint8List _cameraImageToBytes(CameraImage image) {
    return image.planes[0].bytes; // Y plane만 사용 (그레이스케일)
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  void _clearAllLandmarks() {
    _landmarks.clear();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Pose Landmark Detection'),
        backgroundColor: Colors.blueGrey,
      ),
      body: Column(
        children: [
          Expanded(
            child: _controller == null
                ? Center(child: CircularProgressIndicator())
                : Stack(
                    children: [
                      LayoutBuilder(
                        builder: (context, constraints) {
                          return CameraPreview(_controller!);
                        },
                      ),
                      RepaintBoundary(
                        child: CustomPaint(
                          painter: LandmarkPainter(_landmarks),
                          size: Size.infinite,
                        ),
                      ),
                    ],
                  ),
          ),
          Container(
            padding: const EdgeInsets.all(16),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                ElevatedButton(
                  onPressed: _toggleRecording,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: _isRecording ? Colors.red : Colors.green,
                    foregroundColor: Colors.white,
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(_isRecording ? Icons.stop : Icons.play_arrow),
                      const SizedBox(width: 8),
                      Text(
                        _isRecording ? '중단' : '촬영 시작',
                        style: const TextStyle(fontSize: 16),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class LandmarkPainter extends CustomPainter {
  final List<Offset> landmarks;

  // Paint 객체 정적 캐싱 (메모리 최적화)
  static Paint? _cachedPaint; // 메인 랜드마크용
  static Paint? _cachedShadowPaint; // 그림자 효과용

  LandmarkPainter(this.landmarks);

  @override
  void paint(Canvas canvas, Size size) {
    if (landmarks.isEmpty) return;

    // Paint 객체 지연 초기화 및 캐싱
    _cachedPaint ??= Paint()
      ..color = Colors.red
      ..style = PaintingStyle.fill
      ..isAntiAlias = false; // 성능 향상을 위한 안티앨리어싱 비활성화

    _cachedShadowPaint ??= Paint()
      ..color = Colors.white.withValues(alpha: 0.8)
      ..style = PaintingStyle.fill
      ..isAntiAlias = false;

    // // 모든 랜드마크를 순서대로 그리기
    for (final landmark in landmarks) {
      // 1. 흰색 그림자 (가시성 향상)
      canvas.drawCircle(landmark, 6.5, _cachedShadowPaint!);
      // 2. 빨간색 메인 원
      canvas.drawCircle(landmark, 5.5, _cachedPaint!);
    }
  }

  @override
  bool shouldRepaint(LandmarkPainter oldDelegate) {
    // 랜드마크가 변경될 때마다 다시 그리기
    return true;
  }
}
