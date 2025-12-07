import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:camera/camera.dart';
import 'package:camera_ai_app/screen/analyzescreen.dart';
import 'package:camera_ai_app/screen/camerascreen.dart';
import 'package:camera_ai_app/screen/historyscreen.dart';
import 'package:camera_ai_app/services/imagediagnosisservice.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  
  // ตั้งค่า orientation ให้เป็น portrait เท่านั้น
  await SystemChrome.setPreferredOrientations([
    DeviceOrientation.portraitUp,
    DeviceOrientation.portraitDown,
  ]);
  
  try {
    // เริ่มต้นกล้องและ service ต่างๆ
    final cameras = await availableCameras();
    await ImageDiagnosisService.initialize();
    
    runApp(RiceHealthApp(cameras: cameras));
  } catch (e) {
    // หากเกิดข้อผิดพลาดในการเริ่มต้น แสดง error app
    runApp(ErrorApp(error: e.toString()));
  }
}

class RiceHealthApp extends StatelessWidget {
  final List<CameraDescription> cameras;
  
  const RiceHealthApp({
    super.key, 
    required this.cameras,
  });

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Rice Disease Analyzer',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        fontFamily: 'THSarabunNew',
        primarySwatch: Colors.green,
        appBarTheme: AppBarTheme(
          elevation: 2,
          centerTitle: true,
          titleTextStyle: const TextStyle(
            fontSize: 20,
            fontWeight: FontWeight.bold,
            color: Colors.white,
          ),
          iconTheme: const IconThemeData(color: Colors.white),
        ),
        bottomNavigationBarTheme: BottomNavigationBarThemeData(
          selectedItemColor: Colors.green[800],
          unselectedItemColor: Colors.grey[600],
          backgroundColor: Colors.white,
          type: BottomNavigationBarType.fixed,
        ),
        cardTheme: CardTheme(
          elevation: 3,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
        inputDecorationTheme: InputDecorationTheme(
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(8),
          ),
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 16,
            vertical: 12,
          ),
        ),
      ),
      home: HomePage(cameras: cameras),
    );
  }
}

class ErrorApp extends StatelessWidget {
  final String error;
  
  const ErrorApp({
    super.key, 
    required this.error,
  });

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Error',
      home: Scaffold(
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(32.0),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Icon(
                  Icons.error_outline,
                  size: 64,
                  color: Colors.red,
                ),
                const SizedBox(height: 16),
                const Text(
                  'เกิดข้อผิดพลาดในการเริ่มต้นแอป',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                  ),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 8),
                Text(
                  error,
                  style: const TextStyle(fontSize: 14),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 24),
                ElevatedButton(
                  onPressed: () {
                    // รีสตาร์ทแอป
                    SystemNavigator.pop();
                  },
                  child: const Text('ปิดแอป'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class HomePage extends StatefulWidget {
  final List<CameraDescription> cameras;
  
  const HomePage({
    super.key, 
    required this.cameras,
  });

  @override
  _HomePageState createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> with WidgetsBindingObserver {
  int _selectedIndex = 0;
  Map<String, dynamic>? _diagnosisResult;
  
  // Global keys สำหรับแต่ละ screen

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    super.didChangeAppLifecycleState(state);
    // จัดการเมื่อแอปเข้า background หรือกลับมา foreground
    if (state == AppLifecycleState.paused) {
      // แอปเข้า background
    } else if (state == AppLifecycleState.resumed) {
      // แอปกลับมา foreground - รีเฟรช history หากจำเป็น
      _refreshHistoryIfNeeded();
    }
  }

  void _onItemTapped(int index) {
    setState(() {
      _selectedIndex = index;
    });
  }

  void _updateDiagnosis(Map<String, dynamic> result) {
    setState(() {
      _diagnosisResult = result;
      _selectedIndex = 0; // สลับไปที่ AnalyzeScreen
    });
  }

  void _refreshHistoryIfNeeded() {
    // หาก user อยู่ที่หน้า history ให้รีเฟรช
    if (_selectedIndex == 2) {
      // ส่งสัญญาณให้ HistoryScreen รีเฟรช (หากต้องการ)
    }
  }

  // สร้าง screens แบบ lazy loading
  Widget _buildScreen(int index) {
    switch (index) {
      case 0:
        return AnalyzeScreen(
          key: ValueKey(_diagnosisResult?.hashCode ?? 0),
          diagnosisResult: _diagnosisResult,
        );
      case 1:
        return CameraScreen(
          cameras: widget.cameras,
          onDiagnosis: _updateDiagnosis,
        );
      case 2:
        return const HistoryScreen(); // ลบ parameter history ออก
      default:
        return const SizedBox.shrink();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: IndexedStack(
        index: _selectedIndex,
        children: List.generate(3, _buildScreen),
      ),
      bottomNavigationBar: Container(
        decoration: BoxDecoration(
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(0.1),
              blurRadius: 8,
              offset: const Offset(0, -2),
            ),
          ],
        ),
        child: BottomNavigationBar(
          currentIndex: _selectedIndex,
          onTap: _onItemTapped,
          type: BottomNavigationBarType.fixed,
          backgroundColor: Colors.white,
          selectedItemColor: Colors.green[800],
          unselectedItemColor: Colors.grey[600],
          selectedFontSize: 12,
          unselectedFontSize: 12,
          items: const [
            BottomNavigationBarItem(
              icon: Icon(Icons.analytics),
              activeIcon: Icon(Icons.analytics_rounded),
              label: 'วิเคราะห์',
              tooltip: 'หน้าแสดงผลการวิเคราะห์',
            ),
            BottomNavigationBarItem(
              icon: Icon(Icons.camera_alt),
              activeIcon: Icon(Icons.camera_alt_rounded),
              label: 'กล้อง',
              tooltip: 'หน้าถ่ายภาพ',
            ),
            BottomNavigationBarItem(
              icon: Icon(Icons.history),
              activeIcon: Icon(Icons.history_rounded),
              label: 'ประวัติ',
              tooltip: 'หน้าประวัติการวิเคราะห์',
            ),
          ],
        ),
      ),
    );
  }
}

// Extension สำหรับ utility methods
extension AppExtensions on State {
  void showErrorSnackBar(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: Colors.red,
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  void showSuccessSnackBar(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: Colors.green,
        behavior: SnackBarBehavior.floating,
      ),
    );
  }
}