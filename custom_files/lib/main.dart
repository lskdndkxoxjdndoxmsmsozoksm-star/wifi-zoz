import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'screens.dart';

const String dbUrl = "https://wifi-zoz-default-rtdb.firebaseio.com";
const platform = MethodChannel('com.wifzoz.app/quota');

void main() => runApp(const WifiZozApp());

class WifiZozApp extends StatelessWidget {
  const WifiZozApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Wifi Zoz',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(colorScheme: ColorScheme.fromSeed(seedColor: Colors.teal), useMaterial3: true),
      home: const Directionality(textDirection: TextDirection.rtl, child: RoleSelectionScreen()),
    );
  }
}

class RoleSelectionScreen extends StatefulWidget {
  const RoleSelectionScreen({super.key});
  @override
  State<RoleSelectionScreen> createState() => _RoleSelectionScreenState();
}

class _RoleSelectionScreenState extends State<RoleSelectionScreen> {
  String? savedRole, deviceId, deviceName;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final p = await SharedPreferences.getInstance();
    setState(() {
      savedRole = p.getString('role');
      deviceId = p.getString('deviceId');
      deviceName = p.getString('deviceName');
    });
  }

  @override
  Widget build(BuildContext context) {
    if (savedRole == 'admin') return const AdminDashboard();
    if (savedRole == 'client' && deviceId != null) {
      return ClientScreen(deviceId: deviceId!, deviceName: deviceName ?? 'مستخدم');
    }
    return Scaffold(
      appBar: AppBar(title: const Text('Wifi Zoz - إدارة حصص الواي فاي')),
      body: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Icon(Icons.wifi_lock, size: 80, color: Colors.teal),
            const SizedBox(height: 24),
            const Text('اختر نوع هذا الجهاز:', textAlign: TextAlign.center, style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
            const SizedBox(height: 32),
            ElevatedButton.icon(icon: const Icon(Icons.admin_panel_settings), label: const Text('الجهاز المسؤول (Admin)'), onPressed: _adminDialog),
            const SizedBox(height: 16),
            OutlinedButton.icon(icon: const Icon(Icons.phone_android), label: const Text('جهاز مستخدم (Client)'), onPressed: _clientDialog),
          ],
        ),
      ),
    );
  }

  void _adminDialog() {
    final c = TextEditingController();
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('دخول المسؤول'),
        content: TextField(controller: c, keyboardType: TextInputType.number, maxLength: 4, obscureText: true, decoration: const InputDecoration(labelText: 'الرقم السري (1234)')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('إلغاء')),
          ElevatedButton(
            onPressed: () async {
              if (c.text == '1234') {
                final p = await SharedPreferences.getInstance();
                await p.setString('role', 'admin');
                if (!mounted) return;
                Navigator.pop(ctx);
                setState(() => savedRole = 'admin');
              }
            },
            child: const Text('دخول'),
          ),
        ],
      ),
    );
  }

  void _clientDialog() {
    final c = TextEditingController();
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('تسجيل جهاز مستخدم'),
        content: TextField(controller: c, decoration: const InputDecoration(labelText: 'اسم صاحب الهاتف')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('إلغاء')),
          ElevatedButton(
            onPressed: () async {
              if (c.text.trim().isEmpty) return;
              final id = DateTime.now().millisecondsSinceEpoch.toString();
              final name = c.text.trim();
              await http.put(Uri.parse('$dbUrl/devices/$id.json'), body: jsonEncode({'name': name, 'quota_gb': 1.0, 'used_gb': 0.0, 'blocked': false}));
              final p = await SharedPreferences.getInstance();
              await p.setString('role', 'client');
              await p.setString('deviceId', id);
              await p.setString('deviceName', name);
              if (!mounted) return;
              Navigator.pop(ctx);
              setState(() { savedRole = 'client'; deviceId = id; deviceName = name; });
            },
            child: const Text('تسجيل'),
          ),
        ],
      ),
    );
  }
}
