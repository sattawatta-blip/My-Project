// lib/services/database_service.dart
import 'dart:convert';
import 'dart:io';
import 'package:path_provider/path_provider.dart';
import 'package:path/path.dart' as path;
import 'package:camera_ai_app/models/desease_record.dart';
import 'package:flutter/foundation.dart';

class DatabaseService {
  static const String _fileName = 'disease_records.json';
  static const String _backupFileName = 'disease_records_backup.json';

  // รับ path ของไฟล์ฐานข้อมูล
  static Future<String> get _localPath async {
    final directory = await getApplicationDocumentsDirectory();
    return directory.path;
  }

  // รับ File object ของฐานข้อมูล
  static Future<File> get _localFile async {
    final pathStr = await _localPath;
    return File(path.join(pathStr, _fileName));
  }

  // รับ File object ของไฟล์สำรอง
  static Future<File> get _backupFile async {
    final pathStr = await _localPath;
    return File(path.join(pathStr, _backupFileName));
  }

  // เพิ่ม public method สำหรับรับ file path (สำหรับใช้ใน history screen)
  static Future<String> getFilePath() async {
    final file = await _localFile;
    return file.path;
  }

  // อ่านข้อมูลทั้งหมดจากไฟล์
  static Future<List<DiseaseRecord>> readRecords() async {
    try {
      final file = await _localFile;

      if (!await file.exists()) {
        return [];
      }

      final contents = await file.readAsString();
      if (contents.isEmpty) {
        return [];
      }

      final List<dynamic> jsonList = jsonDecode(contents);
      return jsonList.map((json) {
        if (json is Map<String, dynamic>) {
          return DiseaseRecord.fromJson(json);
        } else {
          throw const FormatException('Invalid JSON format for DiseaseRecord');
        }
      }).toList();
    } catch (e) {
      debugPrint('Error reading records: $e');
      
      // ลองอ่านจากไฟล์สำรอง
      try {
        return await _readBackupRecords();
      } catch (backupError) {
        debugPrint('Error reading backup records: $backupError');
        return [];
      }
    }
  }

  // อ่านข้อมูลจากไฟล์สำรอง
  static Future<List<DiseaseRecord>> _readBackupRecords() async {
    final backupFile = await _backupFile;
    
    if (!await backupFile.exists()) {
      return [];
    }

    final contents = await backupFile.readAsString();
    if (contents.isEmpty) {
      return [];
    }

    final List<dynamic> jsonList = jsonDecode(contents);
    return jsonList.map((json) {
      if (json is Map<String, dynamic>) {
        return DiseaseRecord.fromJson(json);
      } else {
        throw const FormatException('Invalid JSON format for DiseaseRecord');
      }
    }).toList();
  }

  // เขียนข้อมูลทั้งหมดลงไฟล์
  static Future<void> writeRecords(List<DiseaseRecord> records) async {
    try {
      // สร้าง backup ก่อนเขียนข้อมูลใหม่
      await _createBackup();
      
      final file = await _localFile;
      final jsonList = records.map((record) => record.toJson()).toList();
      final jsonString = jsonEncode(jsonList);
      
      // เขียนข้อมูลลงไฟล์
      await file.writeAsString(jsonString, flush: true);
      
      // ตรวจสอบว่าการเขียนสำเร็จหรือไม่
      await _verifyWrite(jsonString);
      
    } catch (e) {
      debugPrint('Error writing records: $e');
      
      // หากเขียนไม่สำเร็จ ลองกู้คืนจาก backup
      try {
        await _restoreFromBackup();
      } catch (restoreError) {
        debugPrint('Error restoring from backup: $restoreError');
      }
      
      rethrow;
    }
  }

  // สร้าง backup ของข้อมูลเดิม
  static Future<void> _createBackup() async {
    try {
      final file = await _localFile;
      if (await file.exists()) {
        final backupFile = await _backupFile;
        await file.copy(backupFile.path);
      }
    } catch (e) {
      debugPrint('Error creating backup: $e');
      // ไม่ throw error เพราะไม่ใช่ critical
    }
  }

  // ตรวจสอบว่าการเขียนข้อมูลสำเร็จหรือไม่
  static Future<void> _verifyWrite(String expectedContent) async {
    try {
      final file = await _localFile;
      final actualContent = await file.readAsString();
      
      if (actualContent != expectedContent) {
        throw Exception('Data verification failed: written data does not match expected data');
      }
    } catch (e) {
      debugPrint('Error verifying write: $e');
      rethrow;
    }
  }

  // กู้คืนข้อมูลจาก backup
  static Future<void> _restoreFromBackup() async {
    final backupFile = await _backupFile;
    if (await backupFile.exists()) {
      final file = await _localFile;
      await backupFile.copy(file.path);
    }
  }

  // เพิ่มข้อมูลใหม่
  static Future<void> writeRecord(DiseaseRecord record) async {
    try {
      final records = await readRecords();
      
      // ตรวจสอบข้อมูลซ้ำ (optional)
      final isDuplicate = records.any((existingRecord) => 
        existingRecord.disease == record.disease &&
        existingRecord.date == record.date &&
        existingRecord.imagePath == record.imagePath
      );
      
      if (!isDuplicate) {
        records.add(record);
        await writeRecords(records);
      } else {
        debugPrint('Duplicate record detected, skipping...');
      }
    } catch (e) {
      debugPrint('Error writing record: $e');
      rethrow;
    }
  }

  // ลบข้อมูลเฉพาะรายการ
  static Future<void> deleteRecord(DiseaseRecord recordToDelete) async {
    try {
      final records = await readRecords();
      
      // หา index ของข้อมูลที่จะลบ
      final index = records.indexWhere((record) => 
        record.disease == recordToDelete.disease &&
        record.date == recordToDelete.date &&
        record.imagePath == recordToDelete.imagePath
      );
      
      if (index != -1) {
        // ลบรูปภาพจาก storage (หากมี)
        if (recordToDelete.imagePath != null && recordToDelete.imagePath!.isNotEmpty) {
          await _deleteImageFile(recordToDelete.imagePath!);
        }
        
        // ลบข้อมูลจาก list
        records.removeAt(index);
        await writeRecords(records);
      } else {
        debugPrint('Record not found for deletion');
      }
    } catch (e) {
      debugPrint('Error deleting record: $e');
      rethrow;
    }
  }

  // ลบไฟล์รูปภาพ
  static Future<void> _deleteImageFile(String imagePath) async {
    try {
      final imageFile = File(imagePath);
      if (await imageFile.exists()) {
        await imageFile.delete();
        debugPrint('Image file deleted: $imagePath');
      }
    } catch (e) {
      debugPrint('Error deleting image file: $e');
      // ไม่ throw error เพราะไม่ใช่ critical
    }
  }

  // ลบข้อมูลทั้งหมด (เปลี่ยนชื่อจาก clearRecords เป็น clearAllRecords)
  static Future<void> clearAllRecords() async {
    try {
      // ลบรูปภาพทั้งหมดก่อน
      final records = await readRecords();
      for (final record in records) {
        if (record.imagePath != null && record.imagePath!.isNotEmpty) {
          await _deleteImageFile(record.imagePath!);
        }
      }
      
      // ลบไฟล์ฐานข้อมูล
      final file = await _localFile;
      if (await file.exists()) {
        await file.delete();
      }
      
      // ลบไฟล์สำรองด้วย
      final backupFile = await _backupFile;
      if (await backupFile.exists()) {
        await backupFile.delete();
      }
      
      debugPrint('All records and images cleared successfully');
    } catch (e) {
      debugPrint('Error clearing all records: $e');
      rethrow;
    }
  }

  // ลบข้อมูลเก่าที่เกินจำนวนที่กำหนด
  static Future<void> cleanupOldRecords({int maxRecords = 100}) async {
    try {
      final records = await readRecords();
      
      if (records.length > maxRecords) {
        // เรียงตามวันที่ใหม่ไปเก่า
        records.sort((a, b) {
          try {
            return DateTime.parse(b.date).compareTo(DateTime.parse(a.date));
          } catch (e) {
            return 0;
          }
        });
        
        // เก็บเฉพาะข้อมูล maxRecords ตัวแรก
        final recordsToKeep = records.take(maxRecords).toList();
        final recordsToDelete = records.skip(maxRecords).toList();
        
        // ลบรูปภาพของข้อมูลที่จะลบ
        for (final record in recordsToDelete) {
          if (record.imagePath != null && record.imagePath!.isNotEmpty) {
            await _deleteImageFile(record.imagePath!);
          }
        }
        
        // บันทึกข้อมูลที่เหลือ
        await writeRecords(recordsToKeep);
        
        debugPrint('Cleaned up ${recordsToDelete.length} old records');
      }
    } catch (e) {
      debugPrint('Error cleaning up old records: $e');
      rethrow;
    }
  }

  // ตรวจสอบขนาดของฐานข้อมูล
  static Future<int> getDatabaseSize() async {
    try {
      final file = await _localFile;
      if (await file.exists()) {
        return await file.length();
      }
      return 0;
    } catch (e) {
      debugPrint('Error getting database size: $e');
      return 0;
    }
  }

  // ส่งออกข้อมูลเป็น JSON string
  static Future<String> exportRecords() async {
    try {
      final records = await readRecords();
      final jsonList = records.map((record) => record.toJson()).toList();
      return jsonEncode(jsonList);
    } catch (e) {
      debugPrint('Error exporting records: $e');
      rethrow;
    }
  }

  // นำเข้าข้อมูลจาก JSON string
  static Future<void> importRecords(String jsonString, {bool overwrite = false}) async {
    try {
      final List<dynamic> jsonList = jsonDecode(jsonString);
      final importedRecords = jsonList.map((json) {
        if (json is Map<String, dynamic>) {
          return DiseaseRecord.fromJson(json);
        } else {
          throw const FormatException('Invalid JSON format for DiseaseRecord');
        }
      }).toList();

      if (overwrite) {
        await writeRecords(importedRecords);
      } else {
        final existingRecords = await readRecords();
        final combinedRecords = [...existingRecords, ...importedRecords];
        
        // ลบข้อมูลซ้ำ
        final uniqueRecords = <DiseaseRecord>[];
        for (final record in combinedRecords) {
          final isDuplicate = uniqueRecords.any((existing) => 
            existing.disease == record.disease &&
            existing.date == record.date &&
            existing.imagePath == record.imagePath
          );
          
          if (!isDuplicate) {
            uniqueRecords.add(record);
          }
        }
        
        await writeRecords(uniqueRecords);
      }
      
      debugPrint('Successfully imported ${importedRecords.length} records');
    } catch (e) {
      debugPrint('Error importing records: $e');
      rethrow;
    }
  }

  // ตรวจสอบสุขภาพของฐานข้อมูล
  static Future<Map<String, dynamic>> getDatabaseHealth() async {
    try {
      final records = await readRecords();
      final file = await _localFile;
      final backupFile = await _backupFile;
      
      int corruptedRecords = 0;
      int missingImages = 0;
      
      for (final record in records) {
        // ตรวจสอบ format ของวันที่
        try {
          DateTime.parse(record.date);
        } catch (e) {
          corruptedRecords++;
        }
        
        // ตรวจสอบรูปภาพ
        if (record.imagePath != null && record.imagePath!.isNotEmpty) {
          final imageFile = File(record.imagePath!);
          if (!await imageFile.exists()) {
            missingImages++;
          }
        }
      }
      
      return {
        'totalRecords': records.length,
        'databaseExists': await file.exists(),
        'backupExists': await backupFile.exists(),
        'databaseSize': await getDatabaseSize(),
        'corruptedRecords': corruptedRecords,
        'missingImages': missingImages,
        'isHealthy': corruptedRecords == 0 && missingImages == 0,
      };
    } catch (e) {
      debugPrint('Error checking database health: $e');
      return {
        'error': e.toString(),
        'isHealthy': false,
      };
    }
  }
}