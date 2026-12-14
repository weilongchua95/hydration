
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../services/error_log_service.dart';

/// 本地错误日志页：最近错误列表，可复制发给开发者排查。
class ErrorLogScreen extends StatefulWidget {
  const ErrorLogScreen({super.key});

  @override
  State<ErrorLogScreen> createState() => _ErrorLogScreenState();
}

class _ErrorLogScreenState extends State<ErrorLogScreen> {
  List<String> _logs = const [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final logs = await ErrorLogService.load();
    if (mounted) {
      setState(() {
        _logs = logs;
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('错误日志'),
        actions: [
          IconButton(
            icon: const Icon(Icons.copy),
            tooltip: '复制全部',
            onPressed: _logs.isEmpty
                ? null
                : () async {
                    await Clipboard.setData(
                        ClipboardData(text: _logs.join('\n\n')));
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('已复制全部错误日志')),
                      );
                    }
                  },
          ),
          IconButton(
            icon: const Icon(Icons.delete_outline),
            tooltip: '清空',
            onPressed: _logs.isEmpty
                ? null
                : () async {
                    await ErrorLogService.clear();
                    await _load();
                  },
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _logs.isEmpty
              ? const Center(child: Text('没有错误记录，很好。'))
              : ListView.separated(
                  padding: const EdgeInsets.all(16),
                  itemCount: _logs.length,
                  separatorBuilder: (_, __) => const Divider(),
                  itemBuilder: (_, i) => SelectableText(
                    _logs[i],
                    style: const TextStyle(fontSize: 13),
                  ),
                ),
    );
  }
}
