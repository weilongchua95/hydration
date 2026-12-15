import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../models/day_record.dart';
import '../providers/app_state.dart';
import '../services/glass_image_service.dart';
import '../widgets/glass_man.dart';

const _kBlue = Color(0xFF0B84D8);
const _kDark = Color(0xFF16324A);
const _kMuted = Color(0xFF6E8CA3);

class HomeScreen extends StatefulWidget {
  final VoidCallback? onOpenSettings;

  const HomeScreen({super.key, this.onOpenSettings});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  Timer? _ticker;
  String? _glassBase64Cache;
  Uint8List? _glassBytesCache;
  bool _makingGlass = false;

  Uint8List? _glassBytes(String? base64) {
    if (base64 == null || base64.isEmpty) return null;
    if (_glassBase64Cache != base64) {
      _glassBase64Cache = base64;
      try {
        _glassBytesCache = base64Decode(base64);
      } catch (_) {
        _glassBytesCache = null;
      }
    }
    return _glassBytesCache;
  }

  Future<void> _uploadGlass() async {
    final state = context.read<AppState>();
    final profile = state.profile;
    if (profile == null || _makingGlass) return;
    setState(() => _makingGlass = true);
    try {
      final base64 = await GlassImageService.pickAndMakeGlass();
      if (base64 == null) return;
      await state.updateProfile(profile.copyWith(glassImageBase64: base64));
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('玻璃人做好了，水会在你的轮廓里面涨')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
              content: Text(e.toString().replaceFirst('Exception: ', ''))),
        );
      }
    } finally {
      if (mounted) setState(() => _makingGlass = false);
    }
  }

  static const _quickAmounts = [200, 250, 300, 500, 1000];

  @override
  void initState() {
    super.initState();
    // 每秒刷新倒计时
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _ticker?.cancel();
    super.dispose();
  }

  Future<void> _customAmount(BuildContext context) async {
    final controller = TextEditingController();
    final amount = await showDialog<int>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('自定义喝水量'),
        content: TextField(
          controller: controller,
          keyboardType: TextInputType.number,
          autofocus: true,
          decoration: const InputDecoration(
            labelText: '毫升 ml',
            border: OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () {
              final value = int.tryParse(controller.text.trim());
              Navigator.pop(dialogContext, value);
            },
            child: const Text('添加'),
          ),
        ],
      ),
    );
    if (amount != null && amount > 0 && context.mounted) {
      await context.read<AppState>().addDrink(amount);
    }
  }

  void _showHistoryArchive(BuildContext context) {
    final state = context.read<AppState>();
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (sheetContext) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
            child: StreamBuilder<List<DayRecord>>(
              stream: state.watchHistory(),
              builder: (context, snapshot) {
                Widget content;
                if (snapshot.connectionState == ConnectionState.waiting) {
                  content = const Padding(
                    padding: EdgeInsets.all(32),
                    child: Center(child: CircularProgressIndicator()),
                  );
                } else if (snapshot.hasError) {
                  content = const Padding(
                    padding: EdgeInsets.all(32),
                    child: Center(child: Text('历史记录读取失败，请检查网络后再试')),
                  );
                } else {
                  final days = snapshot.data ?? const <DayRecord>[];
                  if (days.isEmpty) {
                    content = const Padding(
                      padding: EdgeInsets.all(32),
                      child: Center(child: Text('还没有历史记录')),
                    );
                  } else {
                    content = ConstrainedBox(
                      constraints: BoxConstraints(
                        maxHeight: MediaQuery.of(context).size.height * 0.55,
                      ),
                      child: ListView.separated(
                        shrinkWrap: true,
                        itemCount: days.length,
                        separatorBuilder: (_, __) => const SizedBox(height: 10),
                        itemBuilder: (context, i) {
                          final day = days[i];
                          final isToday = day.dateKey == state.todayKey;
                          return Container(
                            padding: const EdgeInsets.all(14),
                            decoration: BoxDecoration(
                              color: const Color(0xFFF2F8FC),
                              borderRadius: BorderRadius.circular(16),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Row(
                                  children: [
                                    Expanded(
                                      child: Text(
                                        '${day.dateKey}${isToday ? '（今天）' : ''}',
                                        style: const TextStyle(
                                          fontSize: 16,
                                          fontWeight: FontWeight.w600,
                                          color: _kDark,
                                        ),
                                      ),
                                    ),
                                    Text(
                                      '${day.totalMl} / ${day.goalMl} ml'
                                      '（${(day.percent * 100).round()}%）',
                                      style: const TextStyle(
                                        fontSize: 16,
                                        fontWeight: FontWeight.bold,
                                        color: _kBlue,
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 8),
                                ClipRRect(
                                  borderRadius: BorderRadius.circular(6),
                                  child: LinearProgressIndicator(
                                    value: day.percent,
                                    minHeight: 8,
                                    backgroundColor: const Color(0xFFDCEBF5),
                                    color: _kBlue,
                                  ),
                                ),
                              ],
                            ),
                          );
                        },
                      ),
                    );
                  }
                }
                return Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        const Expanded(
                          child: Text(
                            '当前账号历史每日归档',
                            style: TextStyle(
                              fontSize: 20,
                              fontWeight: FontWeight.bold,
                              color: _kDark,
                            ),
                          ),
                        ),
                        IconButton(
                          onPressed: () => Navigator.pop(sheetContext),
                          icon: const Icon(Icons.close),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    content,
                    const SizedBox(height: 12),
                    OutlinedButton(
                      onPressed: () => Navigator.pop(sheetContext),
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                      child: const Text('关闭', style: TextStyle(fontSize: 16)),
                    ),
                  ],
                );
              },
            ),
          ),
        );
      },
    );
  }

  String _countdownText(DateTime next) {
    final diff = next.difference(DateTime.now());
    if (diff.isNegative || diff.inSeconds <= 0) return '现在';
    final m = diff.inMinutes;
    final s = diff.inSeconds % 60;
    return '${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}';
  }

  Widget _card({required Widget child, EdgeInsets? padding}) {
    return Container(
      padding: padding ?? const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: _kBlue.withValues(alpha: 0.08),
            blurRadius: 16,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: child,
    );
  }

  Widget _statCard({
    required String label,
    required String value,
    String? unit,
    String? sub,
    double? progress,
  }) {
    return _card(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label,
              style: const TextStyle(fontSize: 13, color: _kMuted)),
          const SizedBox(height: 6),
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Flexible(
                child: Text(
                  value,
                  style: const TextStyle(
                    fontSize: 26,
                    fontWeight: FontWeight.bold,
                    color: _kDark,
                  ),
                ),
              ),
              if (unit != null)
                Text(' $unit',
                    style: const TextStyle(fontSize: 13, color: _kMuted)),
            ],
          ),
          const SizedBox(height: 6),
          if (progress != null)
            ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: LinearProgressIndicator(
                value: progress,
                minHeight: 6,
                backgroundColor: const Color(0xFFDCEBF5),
                color: _kBlue,
              ),
            ),
          if (sub != null)
            Text(sub,
                style: const TextStyle(fontSize: 12, color: _kBlue)),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final profile = state.profile;
    final nickname = (profile?.nickname.isNotEmpty ?? false)
        ? profile!.nickname
        : '我';
    final percent = state.todayPercent;
    final plan = state.pacing;
    final remaining = plan.remainingMl;
    final timeFormat = DateFormat('h:mm a');
    final now = DateTime.now();
    final dateText = '${now.month}月${now.day}日';

    return Scaffold(
      backgroundColor: const Color(0xFFEAF4FB),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // 标题区
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 52,
                    height: 52,
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        colors: [Color(0xFF35A7F0), Color(0xFF0B6FC4)],
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      ),
                      borderRadius: BorderRadius.circular(16),
                    ),
                    alignment: Alignment.center,
                    child: const Text('水',
                        style: TextStyle(
                            color: Colors.white,
                            fontSize: 24,
                            fontWeight: FontWeight.bold)),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '$nickname的专属世界',
                          style: const TextStyle(
                            fontSize: 22,
                            fontWeight: FontWeight.bold,
                            color: _kDark,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          '账号：${profile?.email ?? ''} · $dateText · 午夜 12:00am 自动归零',
                          style:
                              const TextStyle(fontSize: 13, color: _kMuted),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              // 功能按钮行（无云端配置）
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () => _showHistoryArchive(context),
                      icon: const Icon(Icons.history, size: 18),
                      label: const Text('历史归档'),
                      style: OutlinedButton.styleFrom(
                        backgroundColor: Colors.white,
                        foregroundColor: _kDark,
                        side: BorderSide.none,
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: widget.onOpenSettings,
                      icon: const Icon(Icons.settings, size: 18),
                      label: const Text('设置'),
                      style: OutlinedButton.styleFrom(
                        backgroundColor: Colors.white,
                        foregroundColor: _kDark,
                        side: BorderSide.none,
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Align(
                alignment: Alignment.centerLeft,
                child: FilledButton.icon(
                  onPressed: () async {
                    await state.logout();
                  },
                  icon: const Icon(Icons.swap_horiz, size: 18),
                  label: const Text('切换账号 / 退出'),
                  style: FilledButton.styleFrom(
                    backgroundColor: _kDark,
                    padding: const EdgeInsets.symmetric(
                        horizontal: 16, vertical: 12),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              // 顶部三卡
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: _statCard(
                      label: '当前进度',
                      value: '${(percent * 100).round()}',
                      unit: '%',
                      progress: percent,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _statCard(
                      label: '今日已喝',
                      value: '${state.todayTotalMl}',
                      unit: 'ml',
                      sub: '目标 ${state.goalMl} ml',
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _statCard(
                      label: '距离目标还差',
                      value: '$remaining',
                      unit: 'ml',
                      sub: remaining > 0 ? '少量多次…' : '已达标',
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              // 玻璃人卡片
              _card(
                child: Column(
                  children: [
                    Row(
                      children: [
                        OutlinedButton.icon(
                          onPressed: _makingGlass ? null : _uploadGlass,
                          icon: _makingGlass
                              ? const SizedBox(
                                  width: 16,
                                  height: 16,
                                  child:
                                      CircularProgressIndicator(strokeWidth: 2),
                                )
                              : const Icon(Icons.upload, size: 16),
                          label: Text(_makingGlass ? '制作中…' : '上传我的玻璃人'),
                          style: OutlinedButton.styleFrom(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 12, vertical: 8),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                        ),
                        const Spacer(),
                        Icon(
                          state.reminderSettings.sound
                              ? Icons.notifications_active_outlined
                              : Icons.notifications_off_outlined,
                          size: 18,
                          color: _kMuted,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          state.reminderSettings.enabled
                              ? (state.reminderSettings.sound
                                  ? '提示音开'
                                  : '提醒开 · 静音')
                              : '提醒关',
                          style:
                              const TextStyle(fontSize: 13, color: _kMuted),
                        ),
                      ],
                    ),
                    Stack(
                      alignment: Alignment.bottomRight,
                      children: [
                        GlassMan(
                          percent: percent,
                          height: 340,
                          imageBytes: _glassBytes(profile?.glassImageBase64),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 10, vertical: 4),
                          decoration: BoxDecoration(
                            color: const Color(0xFFE3F2FC),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Text(
                            '${(percent * 100).round()}% · ${state.todayTotalMl}ml',
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.bold,
                              color: _kBlue,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text(
                      hydrationStatusText(percent),
                      style: const TextStyle(
                          fontSize: 15, color: _kMuted),
                    ),
                    const Divider(height: 28),
                    // 下次补水倒计时
                    if (plan.goalDone)
                      const Row(
                        children: [
                          Icon(Icons.check_circle, color: Colors.green),
                          SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              '今日目标完成，不用再硬喝了',
                              style: TextStyle(
                                  fontSize: 16, fontWeight: FontWeight.w600),
                            ),
                          ),
                        ],
                      )
                    else
                      Row(
                        children: [
                          const Icon(Icons.timer_outlined, color: _kBlue),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text('下次小口补水倒计时',
                                    style: TextStyle(
                                        fontSize: 13, color: _kMuted)),
                                Text(
                                  _countdownText(plan.nextDrinkAt),
                                  style: const TextStyle(
                                    fontSize: 24,
                                    fontWeight: FontWeight.bold,
                                    color: _kDark,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              const Text('建议喝',
                                  style: TextStyle(
                                      fontSize: 13, color: _kMuted)),
                              Text(
                                '${plan.suggestedMl} ml',
                                style: const TextStyle(
                                  fontSize: 20,
                                  fontWeight: FontWeight.bold,
                                  color: _kBlue,
                                ),
                              ),
                              Text(
                                '每 ${state.reminderSettings.intervalMinutes} 分钟',
                                style: const TextStyle(
                                    fontSize: 12, color: _kMuted),
                              ),
                            ],
                          ),
                        ],
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              // 记录喝水
              _card(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        const Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('记录喝水',
                                  style: TextStyle(
                                      fontSize: 18,
                                      fontWeight: FontWeight.bold,
                                      color: _kDark)),
                              SizedBox(height: 2),
                              Text(
                                '每次建议 150ml-250ml 小口慢饮，水位会平滑上涨',
                                style:
                                    TextStyle(fontSize: 12, color: _kMuted),
                              ),
                            ],
                          ),
                        ),
                        TextButton.icon(
                          onPressed: state.todayEntries.isEmpty
                              ? null
                              : state.undoLastDrink,
                          icon: const Icon(Icons.undo, size: 18),
                          label: const Text('撤销上一笔'),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 10,
                      runSpacing: 10,
                      children: [
                        for (final amount in _quickAmounts)
                          SizedBox(
                            width: 96,
                            child: OutlinedButton(
                              onPressed: () => state.addDrink(amount),
                              style: OutlinedButton.styleFrom(
                                padding:
                                    const EdgeInsets.symmetric(vertical: 12),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(16),
                                ),
                                side: const BorderSide(
                                    color: Color(0xFFCFE6F5)),
                              ),
                              child: Column(
                                children: [
                                  const Text('+',
                                      style: TextStyle(
                                          fontSize: 13, color: _kBlue)),
                                  Text('$amount',
                                      style: const TextStyle(
                                          fontSize: 20,
                                          fontWeight: FontWeight.bold,
                                          color: _kDark)),
                                  const Text('ml',
                                      style: TextStyle(
                                          fontSize: 12, color: _kMuted)),
                                ],
                              ),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    OutlinedButton.icon(
                      onPressed: () => _customAmount(context),
                      icon: const Icon(Icons.add),
                      label: const Text('自定义毫升数添加'),
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              // 近60分钟节奏监测
              _card(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Icon(Icons.circle,
                            size: 10,
                            color: plan.dangerFast ? Colors.red : (plan.tooFast ? Colors.orange : Colors.green)),
                        const SizedBox(width: 8),
                        const Text('喝水节奏监测',
                            style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.bold,
                                color: _kDark)),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 10, vertical: 4),
                      decoration: BoxDecoration(
                        color: plan.dangerFast
                            ? const Color(0xFFFFE3E3)
                            : (plan.tooFast
                                ? const Color(0xFFFFF1D6)
                                : const Color(0xFFE2F5E9)),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        plan.dangerFast ? '喝太猛了，会尿频，先停一下' : (plan.tooFast ? '喝太快了，慢一点' : '吸收节奏良好'),
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: plan.dangerFast
                              ? Colors.red.shade700
                              : (plan.tooFast
                                  ? Colors.orange.shade800
                                  : Colors.green.shade700),
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: Text('最近 30 分钟：${plan.last30MinMl} ml · 最近 1 小时：${plan.lastHourMl} ml',
                              style: const TextStyle(fontSize: 13)),
                        ),
                        const Text('提醒线：30 分钟 300 ml / 1 小时 500 ml',
                            style:
                                TextStyle(fontSize: 13, color: _kMuted)),
                      ],
                    ),
                    const SizedBox(height: 8),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(4),
                      child: LinearProgressIndicator(
                        value: (plan.lastHourMl / 1000).clamp(0.0, 1.0),
                        minHeight: 6,
                        backgroundColor: const Color(0xFFDCEBF5),
                        color: plan.dangerFast ? Colors.red : (plan.tooFast ? Colors.orange : _kBlue),
                      ),
                    ),
                    const SizedBox(height: 8),
                    const Text(
                      '30 分钟超过 300ml 或 1 小时超过 500ml 就提醒慢一点；1 小时超过 1000ml 是红色警告，容易尿频。分次小口喝，吸收更好。',
                      style: TextStyle(fontSize: 12, color: _kMuted),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              // 今日饮水记录
              _card(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        const Text('今日饮水记录',
                            style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.bold,
                                color: _kDark)),
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 8, vertical: 2),
                          decoration: BoxDecoration(
                            color: const Color(0xFFE3F2FC),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Text('${state.todayEntries.length} 次',
                              style: const TextStyle(
                                  fontSize: 12, color: _kBlue)),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    if (state.todayEntries.isEmpty)
                      const Text('今天还没有记录，喝一杯按上面的按钮。',
                          style: TextStyle(color: _kMuted))
                    else
                      for (var i = state.todayEntries.length - 1; i >= 0; i--)
                        ListTile(
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                          leading: CircleAvatar(
                            radius: 14,
                            backgroundColor: const Color(0xFFE3F2FC),
                            child: Text('${i + 1}',
                                style: const TextStyle(
                                    fontSize: 12, color: _kBlue)),
                          ),
                          title: Text(
                              '+${state.todayEntries[i].amountMl} ml',
                              style:
                                  const TextStyle(fontWeight: FontWeight.w600)),
                          subtitle: Text(
                              timeFormat.format(state.todayEntries[i].time)),
                          trailing: IconButton(
                            icon: const Icon(Icons.close, size: 18),
                            onPressed: () => state.deleteEntry(i),
                          ),
                        ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
