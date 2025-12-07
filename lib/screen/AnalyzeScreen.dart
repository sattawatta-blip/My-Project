import 'package:flutter/material.dart';
import 'package:camera_ai_app/services/imagediagnosisservice.dart';
import 'dart:io';

class AnalyzeScreen extends StatelessWidget {
  final Map<String, dynamic>? diagnosisResult;

  const AnalyzeScreen({super.key, this.diagnosisResult});

  @override
  Widget build(BuildContext context) {
    if (diagnosisResult == null || diagnosisResult!.isEmpty) {
      return Scaffold(
        appBar: AppBar(
          title: const Text('ข้อมูลโรค'),
          backgroundColor: Colors.green[600],
          foregroundColor: Colors.white,
        ),
        body: const Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                Icons.info_outline,
                size: 64,
                color: Colors.grey,
              ),
              SizedBox(height: 16),
              Text(
                'ไม่มีข้อมูลการวินิจฉัย',
                style: TextStyle(fontSize: 18, color: Colors.grey),
              ),
              SizedBox(height: 8),
              Text(
                'กรุณาถ่ายภาพหรือเลือกภาพจากคลังก่อน',
                style: TextStyle(fontSize: 14, color: Colors.grey),
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      );
    }

    // ใช้ label ที่ service ส่งมา (ที่แปลเป็นภาษาไทยแล้ว)
    final diseaseLabel = diagnosisResult!['label'] ?? 'Unknown';
    
    // หา raw label จาก top_predictions หรือใช้ index
    String rawLabel = _extractRawLabel();
    
    // ใช้ raw label เพื่อดึงข้อมูลโรค
    final diseaseInfo = ImageDiagnosisService.getDiseaseInfo(rawLabel);

    // จัดการ confidence แบบง่าย
    double confidencePercentage = _getConfidencePercentage();

    String confidenceLevel = '';
    Color confidenceColor = Colors.black;
    if (confidencePercentage >= 80) {
      confidenceLevel = '(สูงมาก)';
      confidenceColor = Colors.green;
    } else if (confidencePercentage >= 60) {
      confidenceLevel = '(สูง)';
      confidenceColor = Colors.blue;
    } else if (confidencePercentage >= 40) {
      confidenceLevel = '(ปานกลาง)';
      confidenceColor = Colors.orange;
    } else {
      confidenceLevel = '(ต่ำ)';
      confidenceColor = Colors.red;
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text('ข้อมูลโรค'),
        backgroundColor: Colors.green[600],
        foregroundColor: Colors.white,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // แสดงภาพถ้ามี imagePath
            if (diagnosisResult!['imagePath'] != null)
              Container(
                height: 200,
                width: double.infinity,
                decoration: BoxDecoration(
                  border: Border.all(color: Colors.grey),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: Image.file(
                    File(diagnosisResult!['imagePath']),
                    fit: BoxFit.cover,
                  ),
                ),
              ),
            if (diagnosisResult!['imagePath'] != null) const SizedBox(height: 16),
            
            // ผลการวินิจฉัย
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.green[50],
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: Colors.green[200]!),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'ผลการวินิจฉัย',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w500,
                      color: Colors.green[800],
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    diseaseLabel, // ใช้ label ที่แปลแล้ว
                    style: const TextStyle(
                      fontSize: 24,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            
            // ความเชื่อมั่น
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: confidenceColor.withOpacity(0.1),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: confidenceColor.withOpacity(0.3)),
              ),
              child: Row(
                children: [
                  Icon(
                    Icons.analytics_outlined,
                    color: confidenceColor,
                    size: 24,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'ความเชื่อมั่น',
                          style: TextStyle(
                            fontSize: 14,
                            color: confidenceColor,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                        Text(
                          '${confidencePercentage.toStringAsFixed(1)}% $confidenceLevel',
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                            color: confidenceColor,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            
            // แสดง Top 3 predictions ถ้ามี
            if (diagnosisResult!['top_predictions'] != null)
              const SizedBox(height: 16),
            if (diagnosisResult!['top_predictions'] != null)
              _buildTopPredictions(),
              
            const SizedBox(height: 24),
            
            // ข้อมูลโรค
            _buildInfoSection(
              'คำอธิบาย',
              diseaseInfo['description'] ?? 'ไม่มีข้อมูล',
              Icons.info_outline,
              Colors.blue,
            ),
            const SizedBox(height: 16),
            _buildInfoSection(
              'การรักษา',
              diseaseInfo['treatment'] ?? 'ไม่มีข้อมูล',
              Icons.healing,
              Colors.green,
            ),
            const SizedBox(height: 16),
            _buildInfoSection(
              'การป้องกัน',
              diseaseInfo['prevention'] ?? 'ไม่มีข้อมูล',
              Icons.shield_outlined,
              Colors.orange,
            ),
            const SizedBox(height: 24),
            
            // คำเตือนถ้าความเชื่อมั่นต่ำ
            if (confidencePercentage < 60)
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: Colors.amber[50],
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: Colors.amber[300]!),
                ),
                child: Row(
                  children: [
                    Icon(
                      Icons.warning_amber_outlined,
                      color: Colors.amber[700],
                      size: 24,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'คำแนะนำ',
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                              color: Colors.amber[800],
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'ความเชื่อมั่นในการวินิจฉัยค่อนข้างต่ำ ควรปรึกษาผู้เชี่ยวชาญเพิ่มเติม หรือลองถ่ายภาพใหม่ในแสงที่ดีกว่า',
                            style: TextStyle(
                              fontSize: 13,
                              color: Colors.amber[800],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }

  // ดึง raw label จากข้อมูล
  String _extractRawLabel() {
    // ถ้ามี top_predictions ให้ใช้ตัวแรก
    if (diagnosisResult!['top_predictions'] != null && 
        (diagnosisResult!['top_predictions'] as List).isNotEmpty) {
      final topPrediction = (diagnosisResult!['top_predictions'] as List)[0];
      if (topPrediction['raw_label'] != null) {
        return topPrediction['raw_label'];
      }
    }
    
    // ถ้าไม่มี ให้ลองแปลงจาก label ที่มี
    final cleanLabel = diagnosisResult!['label'] ?? '';
    if (cleanLabel.contains('โรคไหม้')) return 'blastdiseasse';
    if (cleanLabel.contains('จุดสีน้ำตาล')) return 'brownspotdisease';
    if (cleanLabel.contains('ขอบใบแห้ง')) return 'sheathblightdisease';
    if (cleanLabel.contains('ปกติ') || cleanLabel.contains('Healthy')) return 'nomalrice';
    
    return 'nomalrice'; // default
  }

  // จัดการ confidence percentage
  double _getConfidencePercentage() {
    if (diagnosisResult!['confidence_percentage'] != null) {
      final confPercent = diagnosisResult!['confidence_percentage'];
      if (confPercent is String) {
        return double.tryParse(confPercent) ?? 0.0;
      } else if (confPercent is num) {
        return confPercent.toDouble();
      }
    } else if (diagnosisResult!['confidence'] != null) {
      final confidence = diagnosisResult!['confidence'];
      if (confidence is num) {
        return confidence.toDouble() * 100;
      }
    }
    return 0.0;
  }

  // แสดง Top 3 predictions
  Widget _buildTopPredictions() {
    final topPredictions = diagnosisResult!['top_predictions'] as List;
    
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.grey[50],
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.grey[300]!),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.list_alt, color: Colors.grey[700], size: 20),
              const SizedBox(width: 8),
              Text(
                'ผลลัพธ์ทั้งหมด',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                  color: Colors.grey[800],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          ...topPredictions.asMap().entries.map((entry) {
            final index = entry.key;
            final prediction = entry.value;
            final confidence = double.tryParse(prediction['confidence_percentage']?.toString() ?? '0') ?? 0.0;
            
            return Padding(
              padding: EdgeInsets.only(bottom: index < topPredictions.length - 1 ? 8 : 0),
              child: Row(
                children: [
                  Container(
                    width: 24,
                    height: 24,
                    decoration: BoxDecoration(
                      color: index == 0 ? Colors.green : Colors.grey[300],
                      shape: BoxShape.circle,
                    ),
                    child: Center(
                      child: Text(
                        '${index + 1}',
                        style: TextStyle(
                          color: index == 0 ? Colors.white : Colors.grey[600],
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      prediction['label'] ?? 'Unknown',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: index == 0 ? FontWeight.w600 : FontWeight.normal,
                      ),
                    ),
                  ),
                  Text(
                    '${confidence.toStringAsFixed(1)}%',
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w500,
                      color: Colors.grey[600],
                    ),
                  ),
                ],
              ),
            );
          }).toList(),
        ],
      ),
    );
  }

  Widget _buildInfoSection(String title, String content, IconData icon, Color color) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: color.withOpacity(0.05),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withOpacity(0.2)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, color: color, size: 20),
              const SizedBox(width: 8),
              Text(
                title,
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                  color: color,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            content,
            style: const TextStyle(
              fontSize: 15,
              height: 1.5,
              color: Colors.black87,
            ),
          ),
        ],
      ),
    );
  }
}