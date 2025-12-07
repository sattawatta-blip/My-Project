import 'dart:io';
import 'dart:typed_data';
import 'dart:convert';
import 'package:flutter/services.dart';
import 'package:image/image.dart' as img;
import 'package:tflite_flutter/tflite_flutter.dart';
import 'dart:math' show max, exp;

class ImageDiagnosisService {
  static Interpreter? _interpreter;
  static List<String> _labels = [];
  static bool _isInitialized = false;

  // Model configuration for ResNet
  static const int INPUT_SIZE = 224;
  static const int NUM_CHANNELS = 3;

  // โหลดโมเดลและ labels
  static Future<void> initialize() async {
    if (_isInitialized) {
      dispose();
    }

    try {
      print('Starting ImageDiagnosisService initialization...');
      
      // โหลดโมเดล TFLite
      final modelFile = await rootBundle.load('assets/resnet_rice_disease21.tflite');
      final modelBytes = modelFile.buffer.asUint8List();
      _interpreter = Interpreter.fromBuffer(modelBytes);

      if (_interpreter == null) {
        throw Exception('Failed to create interpreter');
      }

      print('Model loaded successfully');
      
      // โหลด labels
      await _loadLabels();

      _isInitialized = true;
      print('ImageDiagnosisService initialized successfully. Labels: ${_labels.length}');
      print('Available labels: $_labels');
      
      // Print model info for debugging
      final modelInfo = getModelInfo();
      print('Model Info: $modelInfo');
      
    } catch (e) {
      print('Error initializing ImageDiagnosisService: $e');
      _isInitialized = false;
      rethrow;
    }
  }

  // โหลด labels จากไฟล์
  static Future<void> _loadLabels() async {
    try {
      print('Loading labels...');
      
      // ลองโหลดจาก class_mapping.json
      try {
        final mappingData = await rootBundle.loadString('assets/models/class_mapping.json');
        final mapping = jsonDecode(mappingData) as Map<String, dynamic>;
        
        final maxIndex = mapping.keys.map(int.parse).reduce(max);
        _labels = List.filled(maxIndex + 1, '');
        
        mapping.forEach((key, value) {
          final index = int.parse(key);
          _labels[index] = value.toString();
        });
        
        _labels.removeWhere((label) => label.isEmpty);
        print('Loaded labels from class_mapping.json: $_labels');
        return;
      } catch (e) {
        print('Could not load class_mapping.json: $e');
      }

      // ลองโหลดจาก labels.txt
      try {
        final labelsData = await rootBundle.loadString('assets/labels.txt');
        _labels = labelsData
            .split('\n')
            .where((line) => line.trim().isNotEmpty)
            .map((line) => line.trim())
            .toList();
        print('Loaded labels from labels.txt: $_labels');
        return;
      } catch (e) {
        print('Could not load labels.txt: $e');
      }

      // Fallback to default labels
      _labels = ['blastdiseasse', 'brownspotdisease', 'nomalrice', 'sheathblightdisease'];
      print('Using fallback default labels: $_labels');
    } catch (e) {
      print('Error in _loadLabels: $e');
      _labels = ['unknown'];
    }
  }

  // จำแนกภาพ
  static Future<Map<String, dynamic>> diagnoseImage(String imagePath) async {
    try {
      if (!_isInitialized || _interpreter == null) {
        print('Reinitializing service...');
        await initialize();
      }

      print('Starting image diagnosis for: $imagePath');

      // Validate image
      final isValid = await validateImage(imagePath);
      if (!isValid) {
        throw Exception('Invalid image file');
      }

      // Preprocess image
      final inputTensor = await _preprocessImageForResNet(imagePath);
      if (inputTensor == null) {
        throw Exception('Failed to preprocess image');
      }

      // เตรียม output tensor
      var outputShape = _interpreter!.getOutputTensor(0).shape;
      print('Output shape: $outputShape');
      print('Expected labels count: ${_labels.length}');
      
      if (outputShape.length >= 2 && outputShape[1] != _labels.length) {
        print('WARNING: Model output size (${outputShape[1]}) does not match labels count (${_labels.length})');
        await _loadLabels();
      }
      
      var output = List.generate(outputShape[0], 
        (_) => List.filled(outputShape[1], 0.0)
      );

      // เตรียม input tensor
      var input = List.generate(1, (_) => 
        List.generate(INPUT_SIZE, (_) => 
          List.generate(INPUT_SIZE, (_) => 
            List.filled(NUM_CHANNELS, 0.0)
          )
        )
      );

      // Copy data
      for (int i = 0; i < INPUT_SIZE; i++) {
        for (int j = 0; j < INPUT_SIZE; j++) {
          for (int k = 0; k < NUM_CHANNELS; k++) {
            int index = (i * INPUT_SIZE + j) * NUM_CHANNELS + k;
            input[0][i][j][k] = inputTensor[index];
          }
        }
      }

      // รัน inference
      print('Running inference...');
      _interpreter!.run(input, output);

      // แปลงผลลัพธ์
      List<double> predictions = output[0].cast<double>();
      print('Raw predictions: $predictions');

      // Apply softmax
      //final softmaxScores = _applySoftmax(predictions);
      //print('Softmax scores: $softmaxScores');

      // Find top 3 predictions
      final results = _getTopPredictions(predictions, 3);
      print('Top predictions: $results');

      // Validate results
      for (var result in results) {
        if (result['index'] >= _labels.length) {
          print('WARNING: Prediction index ${result['index']} exceeds labels length ${_labels.length}');
        }
      }

      return {
        'label': _getCleanLabel(results[0]['index']),
        'raw_label': _getRawLabel(results[0]['index']),
        'confidence': results[0]['confidence'],
        'confidence_percentage': (results[0]['confidence'] * 100).toStringAsFixed(2),
        'top_predictions': results.map((r) => {
          'label': _getCleanLabel(r['index']),
          'raw_label': _getRawLabel(r['index']),
          'confidence': r['confidence'],
          'confidence_percentage': (r['confidence'] * 100).toStringAsFixed(2),
        }).toList(),
        'all_scores': results,
        'raw_predictions': predictions,
        'is_confident': results[0]['confidence'] > 0.7,
        'model_info': {
          'labels_count': _labels.length,
          'output_shape': outputShape,
          'labels': _labels,
        }
      };
    } catch (e) {
      print('Error diagnosing image: $e');
      rethrow;
    }
  }

  // Preprocess image สำหรับ ResNet
  static Future<Float32List?> _preprocessImageForResNet(String imagePath) async {
    try {
      final imageFile = File(imagePath);
      if (!await imageFile.exists()) {
        print('Image file does not exist: $imagePath');
        return null;
      }

      final imageBytes = await imageFile.readAsBytes();
      print('Image file size: ${imageBytes.length} bytes');
      
      final decodedImage = img.decodeImage(imageBytes);
      
      if (decodedImage == null) {
        print('Failed to decode image');
        return null;
      }

      print('Original image size: ${decodedImage.width}x${decodedImage.height}');

      // Resize image
      final resizedImage = img.copyResize(
        decodedImage, 
        width: INPUT_SIZE, 
        height: INPUT_SIZE,
        interpolation: img.Interpolation.cubic,
      );

      print('Resized image size: ${resizedImage.width}x${resizedImage.height}');

      // Convert to Float32List [height, width, channels]
      final inputData = Float32List(INPUT_SIZE * INPUT_SIZE * NUM_CHANNELS);
      int index = 0;

      for (int y = 0; y < INPUT_SIZE; y++) {
        for (int x = 0; x < INPUT_SIZE; x++) {
          final pixel = resizedImage.getPixel(x, y);
          
          // Normalize to [0,1] (same as Python)
          double r = pixel.r / 255.0;
          double g = pixel.g / 255.0;
          double b = pixel.b / 255.0;
          
          inputData[index++] = r;
          inputData[index++] = g;
          inputData[index++] = b;
        }
      }

      print('Preprocessed image tensor size: ${inputData.length}');
      print('Sample tensor values: [${inputData[0]}, ${inputData[1]}, ${inputData[2]}]');
      
      return inputData;
    } catch (e) {
      print('Error preprocessing image: $e');
      return null;
    }
  }

  // Apply softmax to convert logits to probabilities
  static List<double> _applySoftmax(List<double> logits) {
    try {
      final maxLogit = logits.reduce(max);
      final expValues = logits.map((x) => exp(x - maxLogit)).toList();
      final sumExp = expValues.reduce((a, b) => a + b);
      
      if (sumExp == 0 || sumExp.isInfinite || sumExp.isNaN) {
        print('Invalid softmax sum: $sumExp');
        return List.filled(logits.length, 1.0 / logits.length);
      }
      
      return expValues.map((x) => x / sumExp).toList();
    } catch (e) {
      print('Error in softmax calculation: $e');
      final minVal = logits.reduce((a, b) => a < b ? a : b);
      final maxVal = logits.reduce((a, b) => a > b ? a : b);
      final range = maxVal - minVal;
      
      if (range == 0) {
        return List.filled(logits.length, 1.0 / logits.length);
      }
      
      final normalized = logits.map((x) => (x - minVal) / range).toList();
      final sum = normalized.reduce((a, b) => a + b);
      return normalized.map((x) => x / sum).toList();
    }
  }

  // Get top N predictions
  static List<Map<String, dynamic>> _getTopPredictions(List<double> scores, int topN) {
    final indexed = scores.asMap().entries.toList();
    indexed.sort((a, b) => b.value.compareTo(a.value));
    
    return indexed
        .take(topN)
        .map((entry) => {
          'index': entry.key,
          'confidence': entry.value,
        })
        .toList();
  }

  // Extract clean label from labels
  static String _getCleanLabel(int index) {
    if (index < 0 || index >= _labels.length) {
      return 'Unknown (Index: $index)';
    }
    
    final label = _labels[index].trim().toLowerCase();
    
    switch (label) {
      case 'blastdiseasse':
      case 'blast':
      case 'blast_disease':
        return 'โรคไหม้ (Blast Disease)';
      case 'brownspotdisease':
      case 'brownspot':
      case 'brown_spot':
      case 'brown_spot_disease':
        return 'โรคใบจุดสีน้ำตาล (Brown Spot)';
      case 'nomalrice':
      case 'normal':
      case 'healthy':
      case 'normal_rice':
        return 'ข้าวปกติ (Healthy)';
      case 'sheathblightdisease':
      case 'sheathblight':
      case 'sheath_blight':
      case 'sheath_blight_disease':
        return 'โรคขอบใบแห้ง (Sheath Blight)';
      default:
        return label.isEmpty ? 'Unknown' : _labels[index];
    }
  }

  // Get raw label
  static String _getRawLabel(int index) {
    if (index < 0 || index >= _labels.length) {
      return 'unknown_index_$index';
    }
    return _labels[index].trim().toLowerCase();
  }

  // Get disease information
  static Map<String, String> getDiseaseInfo(String label) {
    final cleanLabel = label.toLowerCase().trim();
    
    switch (cleanLabel) {
      case 'blastdiseasse':
      case 'blast':
      case 'blast_disease':
        return {
          'name': 'โรคไหม้ (Blast Disease)',
          'description': 'โรคที่เกิดจากเชื้อรา Pyricularia oryzae ทำให้ใบข้าวเกิดแผลสีน้ำตาลคล้ายรูปตา',
          'treatment': 'ใช้สารเคมีป้องกันกำจัด เช่น Tricyclazole หรือ Kasugamycin',
          'prevention': 'หลีกเลี่ยงการใส่ปุ๋ยไนโตรเจนมากเกินไป และรักษาความชื้นในนาให้เหมาะสม'
        };
      case 'brownspotdisease':
      case 'brown_spot_disease':
        return {
          'name': 'โรคใบจุดสีน้ำตาล (Brown Spot)',
          'description': 'โรคที่เกิดจากเชื้อรา Bipolaris oryzae ทำให้เกิดจุดสีน้ำตาลบนใบข้าว',
          'treatment': 'ใช้สารเคมี Mancozeb หรือ Propiconazole',
          'prevention': 'ใช้พันธุ์ต้านทาน ปรับปรุงการระบายน้ำ และหลีกเลี่ยงความชื้นสูง'
        };
      case 'sheathblightdisease':
      case 'sheath_blight_disease':
        return {
          'name': 'โรคใบไหม้ (Sheath Blight)',
          'description': 'โรคที่เกิดจากเชื้อรา Rhizoctonia solani โจมตีกาบใบและลำต้น',
          'treatment': 'ใช้สารเคมี Hexaconazole หรือ Validamycin',
          'prevention': 'หลีกเลี่ยงการปลูกหนาแน่นเกินไป และดูแลระบบระบายน้ำ'
        };
      default:
        return {
          'name': 'ข้าวปกติหรือโรคไม่ทราบชื่อ',
          'description': 'ต้นข้าวสุขภาพดีหรือพบอาการที่ไม่สามารถระบุได้',
          'treatment': 'สังเกตอาการเพิ่มเติมหรือปรึกษาผู้เชี่ยวชาญ',
          'prevention': 'ดูแลรักษาสภาพแวดล้อมให้เหมาะสม'
        };
    }
  }

  // Get model information (for debugging)
  static Map<String, dynamic> getModelInfo() {
    if (_interpreter == null) {
      return {'error': 'Model not initialized'};
    }

    try {
      final inputTensor = _interpreter!.getInputTensor(0);
      final outputTensor = _interpreter!.getOutputTensor(0);
      
      return {
        'initialized': _isInitialized,
        'num_labels': _labels.length,
        'labels': _labels,
        'input_shape': inputTensor.shape,
        'input_type': inputTensor.type.toString(),
        'output_shape': outputTensor.shape,
        'output_type': outputTensor.type.toString(),
        'model_signature': '${inputTensor.shape} -> ${outputTensor.shape}',
      };
    } catch (e) {
      return {'error': 'Failed to get model info: $e'};
    }
  }

  // Clean up resources
  static void dispose() {
    try {
      _interpreter?.close();
      _interpreter = null;
      _isInitialized = false;
      _labels.clear();
      print('ImageDiagnosisService disposed');
    } catch (e) {
      print('Error disposing ImageDiagnosisService: $e');
    }
  }

  // Force reload model and labels
  static Future<void> forceReload() async {
    print('Force reloading ImageDiagnosisService...');
    dispose();
    await initialize();
  }

  // Check if service is ready
  static bool get isInitialized => _isInitialized && _interpreter != null;

  // Get available labels
  static List<String> get labels => List.unmodifiable(_labels);

  // Validate image before processing
  static Future<bool> validateImage(String imagePath) async {
    try {
      final file = File(imagePath);
      if (!await file.exists()) {
        print('Image file does not exist: $imagePath');
        return false;
      }
      
      final bytes = await file.readAsBytes();
      if (bytes.isEmpty) {
        print('Image file is empty');
        return false;
      }
      
      final image = img.decodeImage(bytes);
      
      if (image == null) {
        print('Cannot decode image');
        return false;
      }
      
      if (image.width <= 0 || image.height <= 0) {
        print('Invalid image dimensions: ${image.width}x${image.height}');
        return false;
      }
      
      return true;
    } catch (e) {
      print('Error validating image: $e');
      return false;
    }
  }

  // Test model with dummy data
  static Future<Map<String, dynamic>> testModel() async {
    try {
      if (!_isInitialized || _interpreter == null) {
        await initialize();
      }

      // สร้าง dummy input data
      final dummyInput = Float32List(INPUT_SIZE * INPUT_SIZE * NUM_CHANNELS);
      for (int i = 0; i < dummyInput.length; i++) {
        dummyInput[i] = 0.5; // ค่า neutral [0, 1]
      }

      // แปลงเป็น tensor format
      var input = List.generate(1, (_) => 
        List.generate(INPUT_SIZE, (_) => 
          List.generate(INPUT_SIZE, (_) => 
            List.filled(NUM_CHANNELS, 0.0)
          )
        )
      );

      var outputShape = _interpreter!.getOutputTensor(0).shape;
      var output = List.generate(outputShape[0], 
        (_) => List.filled(outputShape[1], 0.0)
      );

      // Copy dummy data
      for (int i = 0; i < INPUT_SIZE; i++) {
        for (int j = 0; j < INPUT_SIZE; j++) {
          for (int k = 0; k < NUM_CHANNELS; k++) {
            int index = (i * INPUT_SIZE + j) * NUM_CHANNELS + k;
            input[0][i][j][k] = dummyInput[index];
          }
        }
      }

      _interpreter!.run(input, output);
      
      List<double> predictions = output[0].cast<double>();
      final softmaxScores = _applySoftmax(predictions);
      
      return {
        'success': true,
        'raw_predictions': predictions,
        'softmax_scores': softmaxScores,
        'model_info': getModelInfo(),
      };
    } catch (e) {
      return {
        'success': false,
        'error': e.toString(),
        'model_info': getModelInfo(),
      };
    }
  }
}