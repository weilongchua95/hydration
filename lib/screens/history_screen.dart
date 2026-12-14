import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/day_record.dart';
import '../providers/app_state.dart';

class HistoryScreen extends StatelessWidget {
  const HistoryScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    return Scaffold(
      appBar: AppBar(title: const Text('历史记录')),
      body: StreamBuilder<List<DayRecord>>(
        stream: state.watchHistory(),
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError) {
            return const Center(child: Text('历史记录读取失败，请检查网络后再试'));
          }
          final days = snapshot.data ?? const <DayRecord>[];
          if (days.isEmpty) {
            return const Center(child: Text('还没有历史记录'));
          }
          final totalDays = days.length;
          final reachedDays = days.where((d) => d.goalReached).length;
          final average =
              days.fold(0, (sum, d) => sum + d.totalMl) ~/ totalDays;
          final chartDays = days.take(7).toList().reversed.toList();
          final maxTotal =
              chartDays.fold(1, (m, d) => math.max(m, d.totalMl));

          return SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Text(
                      '最近 $totalDays 天：达标 $reachedDays 天，平均每天 $average ml',
                      style: const TextStyle(
                          fontSize: 17, fontWeight: FontWeight.w600),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                const Text('最近 7 天',
                    style:
                        TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                const SizedBox(height: 12),
                SizedBox(
                  height: 160,
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      for (final day in chartDays)
                        Expanded(
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.end,
                            children: [
                              Text('${day.totalMl}',
                                  style: const TextStyle(fontSize: 12)),
                              const SizedBox(height: 4),
                              Container(
                                margin:
                                    const EdgeInsets.symmetric(horizontal: 6),
                                height:
                                    100.0 * day.totalMl / maxTotal + 2,
                                decoration: BoxDecoration(
                                  color: day.goalReached
                                      ? Colors.blue
                                      : Colors.lightBlue.shade200,
                                  borderRadius: const BorderRadius.vertical(
                                      top: Radius.circular(6)),
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(day.dateKey.substring(5),
                                  style: const TextStyle(fontSize: 12)),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
                const Divider(height: 32),
                for (final day in days)
                  ListTile(
                    leading: Icon(
                      day.goalReached
                          ? Icons.check_circle
                          : Icons.radio_button_unchecked,
                      color: day.goalReached ? Colors.green : Colors.grey,
                    ),
                    title: Text(day.dateKey),
                    subtitle: Text(
                        '目标 ${day.goalMl} ml，完成 ${(day.percent * 100).round()}%'),
                    trailing: Text('${day.totalMl} ml',
                        style: const TextStyle(
                            fontSize: 16, fontWeight: FontWeight.bold)),
                  ),
              ],
            ),
          );
        },
      ),
    );
  }
}
