import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:camera_ai_app/services/database_service.dart';
import 'package:camera_ai_app/models/desease_record.dart';
import 'package:camera_ai_app/screen/analyzescreen.dart';

class HistoryScreen extends StatefulWidget {
  const HistoryScreen({super.key});

  @override
  _HistoryScreenState createState() => _HistoryScreenState();
}

class _HistoryScreenState extends State<HistoryScreen> {
  // Constants
  static const double _imageSize = 60.0;
  static const Duration _debounceDelay = Duration(milliseconds: 300);
  static const double _cardElevation = 3.0;
  static const double _borderRadius = 12.0;

  // State variables
  late Future<List<DiseaseRecord>> _records;
  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';
  Timer? _debounceTimer;
  bool _isDeleting = false;

  @override
  void initState() {
    super.initState();
    _records = _loadRecords();
    _setupSearchListener();
  }

  @override
  void dispose() {
    _searchController.dispose();
    _debounceTimer?.cancel();
    super.dispose();
  }

  void _setupSearchListener() {
    _searchController.addListener(() {
      if (_debounceTimer?.isActive ?? false) {
        _debounceTimer!.cancel();
      }
      _debounceTimer = Timer(_debounceDelay, () {
        if (mounted) {
          setState(() {
            _searchQuery = _searchController.text.toLowerCase().trim();
          });
        }
      });
    });
  }

  Future<List<DiseaseRecord>> _loadRecords() async {
    try {
      final dbRecords = await DatabaseService.readRecords();
      // จัดเรียงตามวันที่จากใหม่ไปเก่า
      dbRecords.sort((a, b) {
        try {
          final dateA = DateTime.parse(a.date);
          final dateB = DateTime.parse(b.date);
          return dateB.compareTo(dateA);
        } catch (e) {
          debugPrint('Error parsing date: $e');
          return 0;
        }
      });
      return dbRecords;
    } catch (e) {
      debugPrint('Error loading records: $e');
      return [];
    }
  }

  Future<void> _refreshRecords() async {
    setState(() {
      _records = _loadRecords();
    });
  }

  Future<void> _deleteRecord(DiseaseRecord record) async {
    if (_isDeleting) return;

    try {
      final bool? confirm = await _showDeleteConfirmation(
        title: 'ยืนยันการลบ',
        content: 'คุณต้องการลบประวัติ "${record.disease}" วันที่ ${_formatDate(record.date)} หรือไม่?',
      );

      if (confirm == true) {
        setState(() => _isDeleting = true);
        
        await DatabaseService.deleteRecord(record);
        await _refreshRecords();
        
        if (mounted) {
          _showSuccessSnackBar('ลบประวัติเรียบร้อย');
        }
      }
    } catch (e) {
      debugPrint('Error deleting record: $e');
      if (mounted) {
        _showErrorSnackBar('เกิดข้อผิดพลาดในการลบประวัติ');
      }
    } finally {
      if (mounted) {
        setState(() => _isDeleting = false);
      }
    }
  }

  Future<void> _clearAllRecords() async {
    if (_isDeleting) return;

    try {
      final bool? confirm = await _showDeleteConfirmation(
        title: 'ล้างประวัติทั้งหมด',
        content: 'คุณต้องการล้างประวัติการวิเคราะห์ทั้งหมดหรือไม่? การกระทำนี้ไม่สามารถย้อนกลับได้',
      );

      if (confirm == true) {
        setState(() => _isDeleting = true);
        
        await DatabaseService.clearAllRecords();
        await _refreshRecords();
        
        if (mounted) {
          _showSuccessSnackBar('ล้างประวัติทั้งหมดเรียบร้อย');
        }
      }
    } catch (e) {
      debugPrint('Error clearing records: $e');
      if (mounted) {
        _showErrorSnackBar('เกิดข้อผิดพลาดในการล้างประวัติ');
      }
    } finally {
      if (mounted) {
        setState(() => _isDeleting = false);
      }
    }
  }

  Future<bool?> _showDeleteConfirmation({
    required String title,
    required String content,
  }) {
    return showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: Text(content),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('ยกเลิก'),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text(
              'ลบ',
              style: TextStyle(color: Colors.red),
            ),
          ),
        ],
      ),
    );
  }

  void _showSuccessSnackBar(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: Colors.green,
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  void _showErrorSnackBar(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: Colors.red,
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  String _formatDate(String dateString) {
    try {
      final date = DateTime.parse(dateString);
      return DateFormat('dd/MM/yyyy HH:mm').format(date);
    } catch (e) {
      debugPrint('Error formatting date: $e');
      return dateString;
    }
  }

  bool _imageExists(String? imagePath) {
    if (imagePath == null || imagePath.isEmpty) return false;
    try {
      return File(imagePath).existsSync();
    } catch (e) {
      debugPrint('Error checking image existence: $e');
      return false;
    }
  }

  List<DiseaseRecord> _getFilteredRecords(List<DiseaseRecord> records) {
    if (_searchQuery.isEmpty) return records;
    
    return records.where((record) {
      final diseaseMatch = record.disease.toLowerCase().contains(_searchQuery);
      final dateMatch = _formatDate(record.date).toLowerCase().contains(_searchQuery);
      return diseaseMatch || dateMatch;
    }).toList();
  }

  void _navigateToAnalyzeScreen(DiseaseRecord record) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => AnalyzeScreen(
          diagnosisResult: {
            'label': record.disease,
            'confidence': record.confidence / 100.0,
            'confidence_percentage': record.confidence.toDouble(),
            'raw_label': record.disease,
            'imagePath': record.imagePath,
          },
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'ประวัติการวิเคราะห์',
          semanticsLabel: 'หน้าประวัติการวิเคราะห์โรคพืช',
        ),
        backgroundColor: Colors.green[600],
        foregroundColor: Colors.white,
        elevation: 2,
        actions: [
          IconButton(
            icon: _isDeleting 
              ? const SizedBox(
                  width: 24,
                  height: 24,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
                  ),
                )
              : const Icon(Icons.delete_forever),
            onPressed: _isDeleting ? null : _clearAllRecords,
            tooltip: 'ล้างประวัติทั้งหมด',
          ),
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: _refreshRecords,
            tooltip: 'รีเฟรช',
          ),
        ],
      ),
      body: Column(
        children: [
          _buildSearchField(),
          Expanded(
            child: RefreshIndicator(
              onRefresh: _refreshRecords,
              child: _buildRecordsList(),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSearchField() {
    return Container(
      padding: const EdgeInsets.all(16.0),
      child: TextField(
        controller: _searchController,
        decoration: InputDecoration(
          labelText: 'ค้นหาโรคหรือวันที่...',
          hintText: 'พิมพ์ชื่อโรคหรือวันที่',
          prefixIcon: const Icon(Icons.search),
          suffixIcon: _searchQuery.isNotEmpty
              ? IconButton(
                  icon: const Icon(Icons.clear),
                  onPressed: () {
                    _searchController.clear();
                    setState(() => _searchQuery = '');
                  },
                )
              : null,
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(8.0),
          ),
          contentPadding: const EdgeInsets.symmetric(vertical: 12, horizontal: 16),
        ),
      ),
    );
  }

  Widget _buildRecordsList() {
    return FutureBuilder<List<DiseaseRecord>>(
      future: _records,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                CircularProgressIndicator(),
                SizedBox(height: 16),
                Text('กำลังโหลดประวัติ...'),
              ],
            ),
          );
        }

        if (snapshot.hasError) {
          return _buildErrorState();
        }

        final records = snapshot.data ?? [];
        final filteredRecords = _getFilteredRecords(records);

        if (filteredRecords.isEmpty) {
          return _buildEmptyState();
        }

        return _buildRecordsListView(filteredRecords);
      },
    );
  }

  Widget _buildErrorState() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32.0),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.error_outline,
              size: 64,
              color: Colors.red[300],
            ),
            const SizedBox(height: 16),
            const Text(
              'เกิดข้อผิดพลาดในการโหลดประวัติ',
              style: TextStyle(fontSize: 16),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 16),
            ElevatedButton.icon(
              onPressed: _refreshRecords,
              icon: const Icon(Icons.refresh),
              label: const Text('ลองใหม่'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildEmptyState() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32.0),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              _searchQuery.isEmpty ? Icons.history : Icons.search_off,
              size: 64,
              color: Colors.grey[400],
            ),
            const SizedBox(height: 16),
            Text(
              _searchQuery.isEmpty
                  ? 'ไม่มีประวัติการวิเคราะห์'
                  : 'ไม่พบผลการค้นหา',
              style: TextStyle(
                fontSize: 18,
                color: Colors.grey[600],
              ),
            ),
            if (_searchQuery.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(
                'ลองใช้คำค้นหาอื่น',
                style: TextStyle(
                  fontSize: 14,
                  color: Colors.grey[500],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildRecordsListView(List<DiseaseRecord> records) {
    return ListView.builder(
      padding: const EdgeInsets.all(16),
      itemCount: records.length,
      itemBuilder: (context, index) {
        final record = records[index];
        return _buildRecordCard(record);
      },
    );
  }

  Widget _buildRecordCard(DiseaseRecord record) {
    return Card(
      elevation: _cardElevation,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(_borderRadius),
      ),
      margin: const EdgeInsets.symmetric(vertical: 8),
      child: ListTile(
        contentPadding: const EdgeInsets.all(16),
        leading: _buildRecordImage(record.imagePath),
        title: Text(
          record.disease,
          style: const TextStyle(
            fontWeight: FontWeight.bold,
            fontSize: 16,
          ),
        ),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SizedBox(height: 4),
            Text(
              _formatDate(record.date),
              style: TextStyle(
                color: Colors.grey[600],
                fontSize: 14,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              'ความแม่นยำ: ${record.confidence.toStringAsFixed(1)}%',
              style: TextStyle(
                color: Colors.green[700],
                fontSize: 12,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            IconButton(
              icon: Icon(
                Icons.visibility,
                color: Colors.blue[600],
              ),
              onPressed: () => _navigateToAnalyzeScreen(record),
              tooltip: 'ดูรายละเอียด',
            ),
            IconButton(
              icon: const Icon(
                Icons.delete,
                color: Colors.red,
              ),
              onPressed: _isDeleting ? null : () => _deleteRecord(record),
              tooltip: 'ลบประวัติ',
            ),
          ],
        ),
        onTap: () => _navigateToAnalyzeScreen(record),
      ),
    );
  }

  Widget _buildRecordImage(String? imagePath) {
    if (_imageExists(imagePath)) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(8),
        child: Image.file(
          File(imagePath!),
          width: _imageSize,
          height: _imageSize,
          fit: BoxFit.cover,
          errorBuilder: (context, error, stackTrace) {
            return _buildDefaultImageIcon();
          },
        ),
      );
    }
    
    return _buildDefaultImageIcon();
  }

  Widget _buildDefaultImageIcon() {
    return Container(
      width: _imageSize,
      height: _imageSize,
      decoration: BoxDecoration(
        color: Colors.grey[200],
        borderRadius: BorderRadius.circular(8),
      ),
      child: Icon(
        Icons.image_not_supported,
        size: 30,
        color: Colors.grey[400],
      ),
    );
  }
}