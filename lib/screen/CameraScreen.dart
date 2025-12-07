import 'dart:io';
import 'package:flutter/material.dart';
import 'package:camera/camera.dart';
import 'package:path_provider/path_provider.dart';
import 'package:image_picker/image_picker.dart';
import 'package:camera_ai_app/services/database_service.dart';
import 'package:camera_ai_app/models/desease_record.dart';
import 'package:camera_ai_app/services/imagediagnosisservice.dart';

class CameraScreen extends StatefulWidget {
  final List<CameraDescription> cameras;
  final Function(Map<String, dynamic>) onDiagnosis;

  const CameraScreen({super.key, required this.cameras, required this.onDiagnosis});

  @override
  _CameraScreenState createState() => _CameraScreenState();
}

class _CameraScreenState extends State<CameraScreen> {
  CameraController? _controller;
  Future<void>? _initializeControllerFuture;
  final ImagePicker _picker = ImagePicker();

  // การแมป label ภาษาไทยเป็น raw_label
  static const Map<String, String> labelToRawLabel = {
    'โรคไหม้ (Blast Disease)': 'blastdiseasse',
    'โรคใบจุดสีน้ำตาล (Brown Spot)': 'brownspotdisease',
    'ข้าวปกติ (Healthy)': 'nomalrice',
    'โรคขอบใบแห้ง (Sheath Blight)': 'sheathblightdisease',
    'โรคใบไหม้ (Sheath Blight)': 'sheathblightdisease',
  };

  @override
  void initState() {
    super.initState();
    _initializeCamera();
  }

  Future<void> _initializeCamera() async {
    if (widget.cameras.isNotEmpty) {
      _controller = CameraController(
        widget.cameras[0],
        ResolutionPreset.max, // เปลี่ยนเป็น max เพื่อคุณภาพสูงสุด
      );
      _initializeControllerFuture = _controller!.initialize();
      setState(() {});
    }
  }

  Future<void> _captureAndDiagnose() async {
    try {
      await _initializeControllerFuture;
      final image = await _controller!.takePicture();

      final directory = await getApplicationDocumentsDirectory();
      final imagePath = '${directory.path}/${DateTime.now().millisecondsSinceEpoch}.png'; // เปลี่ยนเป็น .png
      await File(image.path).copy(imagePath);

      print('Captured image saved to: $imagePath');
      await _processImage(imagePath);
    } catch (e) {
      print('Error capturing image: $e');
      _showErrorMessage('เกิดข้อผิดพลาดในการถ่ายภาพ');
    }
  }

  Future<void> _pickImageFromGallery() async {
    try {
      final XFile? image = await _picker.pickImage(
        source: ImageSource.gallery,
        imageQuality: 100, // ปรับเป็น 100 เพื่อลดการบีบอัด
      );

      if (image != null) {
        final directory = await getApplicationDocumentsDirectory();
        final imagePath = '${directory.path}/${DateTime.now().millisecondsSinceEpoch}.png'; // เปลี่ยนเป็น .png
        await File(image.path).copy(imagePath);

        print('Gallery image saved to: $imagePath');
        await _processImage(imagePath);
      }
    } catch (e) {
      print('Error picking image from gallery: $e');
      _showErrorMessage('เกิดข้อผิดพลาดในการเลือกภาพจากคลัง');
    }
  }

  Future<void> _processImage(String imagePath) async {
    try {
      showDialog(
        context: context,
        barrierDismissible: false,
        builder: (BuildContext context) {
          return const AlertDialog(
            content: Row(
              children: [
                CircularProgressIndicator(),
                SizedBox(width: 20),
                Text('กำลังจำแนกภาพ...'),
              ],
            ),
          );
        },
      );

      final result = await ImageDiagnosisService.diagnoseImage(imagePath);

      if (mounted) Navigator.of(context).pop();

      final confidenceValue = result['confidence'] is double
          ? result['confidence']
          : double.tryParse(result['confidence']?.toString() ?? '0.0') ?? 0.0;

      final displayLabel = result['label'] ?? 'Unknown';
      final rawLabel = labelToRawLabel[displayLabel] ?? displayLabel;

      final record = DiseaseRecord(
        date: DateTime.now().toString().split('.')[0],
        disease: displayLabel,
        confidence: (confidenceValue * 100).round(),
        imagePath: imagePath,
      );

      await DatabaseService.writeRecord(record);

      if (mounted) {
        final enhancedResult = Map<String, dynamic>.from(result);
        enhancedResult['confidence'] = confidenceValue;
        enhancedResult['confidence_percentage'] = (confidenceValue * 100).toStringAsFixed(2);
        enhancedResult['raw_label'] = rawLabel;
        enhancedResult['imagePath'] = imagePath;
        widget.onDiagnosis(enhancedResult);
      }
    } catch (e) {
      if (mounted) Navigator.of(context).pop();

      print('Error processing image: $e');
      _showErrorMessage('เกิดข้อผิดพลาดในการจำแนกภาพ');
    }
  }

  void _showErrorMessage(String message) {
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(message)),
      );
    }
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('ถ่ายภาพ'),
        backgroundColor: Colors.green[600],
        foregroundColor: Colors.white,
      ),
      body: FutureBuilder<void>(
        future: _initializeControllerFuture,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.done) {
            return CameraPreview(_controller!);
          } else if (snapshot.hasError) {
            return Center(child: Text('Error: ${snapshot.error}'));
          } else {
            return const Center(child: CircularProgressIndicator());
          }
        },
      ),
      floatingActionButton: Column(
        mainAxisAlignment: MainAxisAlignment.end,
        children: [
          FloatingActionButton(
            heroTag: "gallery_button",
            onPressed: _pickImageFromGallery,
            backgroundColor: Colors.green,
            child: const Icon(Icons.photo_library, color: Colors.white),
          ),
          const SizedBox(height: 16),
          FloatingActionButton(
            heroTag: "camera_button",
            onPressed: _captureAndDiagnose,
            backgroundColor: Colors.blue,
            child: const Icon(Icons.camera, color: Colors.white),
          ),
        ],
      ),
    );
  }
}