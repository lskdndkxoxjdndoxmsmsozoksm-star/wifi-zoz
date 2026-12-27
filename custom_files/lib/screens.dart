import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'main.dart';

class ClientScreen extends StatefulWidget {
  final String deviceId;
  final String deviceName;
  const ClientScreen({super.key, required this.deviceId, required this.deviceName});

  @override
  State<ClientScreen> createState() => _ClientScreenState();
}

class _ClientScreenState extends State<ClientScreen> {
  double quotaGb = 1.0;
  double usedGb = 0.0;
  bool isBlocked = false;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _reqPerms();
    _timer = Timer.periodic(const Duration(seconds: 15), (_) => _sync());
    _sync();
  }

  Future<void> _reqPerms() async {
    try {
      await platform.invokeMethod('requestPermissions');
    } catch (_) {}
  }

  Future<void> _sync() async {
    try {
      final double nativeGb = await platform.invokeMethod('getWifiUsageGb') ?? 0.0;
      final res = await http.get(Uri.parse('$dbUrl/devices/${widget.deviceId}.json'));
      if (res.statusCode == 200 && res.body != 'null') {
        final d = jsonDecode(res.body);
        double sQuota = (d['quota_gb'] ?? 1.0).toDouble();
        double offset = (d['offset_gb'] ?? 0.0).toDouble();
        double curUsed = (nativeGb - offset).clamp(0.0, 9999.0);
        bool block = curUsed >= sQuota;
        await http.patch(
          Uri.parse('$dbUrl/devices/${widget.deviceId}.json'),
          body: jsonEncode({'used_gb': double.parse(curUsed.toStringAsFixed(3)), 'blocked': block}),
        );
        if (block && !isBlocked) await platform.invokeMethod('startVpnBlock');
        if (!block && isBlocked) await platform.invokeMethod('stopVpnBlock');
        if (mounted) {
          setState(() {
            quotaGb = sQuota;
            usedGb = curUsed;
            isBlocked = block;
          });
        }
      }
    } catch (_) {}
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text('مرحباً ${widget.deviceName}')),
      body: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(isBlocked ? Icons.block : Icons.check_circle, size: 90, color: isBlocked ? Colors.red : Colors.green),
            const SizedBox(height: 16),
            Text(
              isBlocked ? 'انتهت حصتك المحددة!\nتم إيقاف الإنترنت لحين تجديد المسؤول' : 'الإنترنت يعمل بشكل طبيعي',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: isBlocked ? Colors.red : Colors.black87),
            ),
            const SizedBox(height: 32),
            LinearProgressIndicator(value: (usedGb / (quotaGb > 0 ? quotaGb : 1)).clamp(0.0, 1.0), minHeight: 14),
            const SizedBox(height: 12),
            Text('المستهلك: ${usedGb.toStringAsFixed(2)} GB من أصل ${quotaGb.toStringAsFixed(2)} GB', style: const TextStyle(fontSize: 16)),
            const SizedBox(height: 24),
            ElevatedButton(onPressed: _reqPerms, child: const Text('تفعيل صلاحيات المراقبة والحظر')),
          ],
        ),
      ),
    );
  }
}

class AdminDashboard extends StatefulWidget {
  const AdminDashboard({super.key});

  @override
  State<AdminDashboard> createState() => _AdminDashboardState();
}

class _AdminDashboardState extends State<AdminDashboard> {
  Map<String, dynamic> devices = {};
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _fetch();
    _timer = Timer.periodic(const Duration(seconds: 10), (_) => _fetch());
  }

  Future<void> _fetch() async {
    try {
      final res = await http.get(Uri.parse('$dbUrl/devices.json'));
      if (res.statusCode == 200 && res.body != 'null' && mounted) {
        setState(() => devices = jsonDecode(res.body));
      }
    } catch (_) {}
  }

  Future<void> _renew(String id, Map<String, dynamic> dev) async {
    double used = (dev['used_gb'] ?? 0.0).toDouble();
    double offset = (dev['offset_gb'] ?? 0.0).toDouble();
    await http.patch(Uri.parse('$dbUrl/devices/$id.json'), body: jsonEncode({'offset_gb': offset + used, 'used_gb': 0.0, 'blocked': false}));
    _fetch();
  }

  void _edit(String id, double oldQ) {
    final c = TextEditingController(text: oldQ.toString());
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('تحديد الحصة (جيجابايت)'),
        content: TextField(controller: c, keyboardType: const TextInputType.numberWithOptions(decimal: true)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('إلغاء')),
          ElevatedButton(
            onPressed: () async {
              final v = double.tryParse(c.text);
              if (v != null && v > 0) {
                await http.patch(Uri.parse('$dbUrl/devices/$id.json'), body: jsonEncode({'quota_gb': v}));
                if (!mounted) return;
                Navigator.pop(ctx);
                _fetch();
              }
            },
            child: const Text('حفظ'),
          ),
        ],
      ),
    );
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('لوحة تحكم المسؤول'), actions: [IconButton(icon: const Icon(Icons.refresh), onPressed: _fetch)]),
      body: devices.isEmpty
          ? const Center(child: Text('لا توجد أجهزة مسجلة حتى الآن'))
          : ListView(
              padding: const EdgeInsets.all(16),
              children: devices.entries.map((e) {
                final d = e.value as Map<String, dynamic>;
                final used = (d['used_gb'] ?? 0.0).toDouble();
                final quota = (d['quota_gb'] ?? 1.0).toDouble();
                final blocked = d['blocked'] == true;
                return Card(
                  margin: const EdgeInsets.only(bottom: 16),
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(d['name'] ?? 'جهاز', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                            Chip(label: Text(blocked ? 'موقوف' : 'نشط'), backgroundColor: blocked ? Colors.red.shade100 : Colors.green.shade100),
                          ],
                        ),
                        const SizedBox(height: 8),
                        LinearProgressIndicator(value: (used / (quota > 0 ? quota : 1)).clamp(0.0, 1.0)),
                        const SizedBox(height: 8),
                        Text('الاستهلاك: ${used.toStringAsFixed(2)} GB / ${quota.toStringAsFixed(2)} GB'),
                        const SizedBox(height: 12),
                        Row(
                          children: [
                            ElevatedButton.icon(icon: const Icon(Icons.restart_alt), label: const Text('تجديد الحصة'), onPressed: () => _renew(e.key, d)),
                            const SizedBox(width: 12),
                            OutlinedButton.icon(icon: const Icon(Icons.edit), label: const Text('تعديل الجيجات'), onPressed: () => _edit(e.key, quota)),
                          ],
                        ),
                      ],
                    ),
                  ),
                );
              }).toList(),
            ),
    );
  }
}

