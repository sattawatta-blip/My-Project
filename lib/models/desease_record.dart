// lib/models/desease_record.dart
class DiseaseRecord {
  final String date;
  final String disease;
  final int confidence;
  final String? imagePath;

  DiseaseRecord({
    required this.date,
    required this.disease,
    required this.confidence,
    this.imagePath,
  });

  factory DiseaseRecord.fromJson(Map<String, dynamic> json) {
    return DiseaseRecord(
      date: json['date'] as String,
      disease: json['disease'] as String,
      confidence: json['confidence'] as int,
      imagePath: json['imagePath'] as String?,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'date': date,
      'disease': disease,
      'confidence': confidence,
      'imagePath': imagePath,
    };
  }
}