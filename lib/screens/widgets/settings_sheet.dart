import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/theme/app_theme.dart';
import '../../core/widgets/edge_fade.dart';
import '../../core/widgets/elastic_press.dart';
import '../../core/widgets/sliding_pill_segment.dart';
import '../../services/ai_advisor_service.dart';
import '../../services/app_controller.dart';
import '../../services/ble_scale_service.dart';

Future<void> showSettingsSheet(
  BuildContext context, {
  required AppController controller,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    builder: (ctx) => _SettingsSheet(controller: controller),
  );
}

class _SettingsSheet extends StatefulWidget {
  const _SettingsSheet({required this.controller});

  final AppController controller;

  @override
  State<_SettingsSheet> createState() => _SettingsSheetState();
}

class _SettingsSheetState extends State<_SettingsSheet> {
  static const _mergeOptions = [0, 3, 5, 15, 30];

  late AiProviderPreset _aiPreset;
  late final TextEditingController _baseUrlCtrl;
  late final TextEditingController _modelCtrl;
  late final TextEditingController _apiKeyCtrl;
  bool _obscureKey = true;
  bool _testingAi = false;
  String? _aiTestResult;
  bool _aiTestSuccess = false;

  @override
  void initState() {
    super.initState();
    final cfg = widget.controller.aiConfig;
    _aiPreset = cfg.preset;
    _baseUrlCtrl = TextEditingController(text: cfg.baseUrl);
    _modelCtrl = TextEditingController(text: cfg.model);
    _apiKeyCtrl = TextEditingController(text: cfg.apiKey);
  }

  @override
  void dispose() {
    _baseUrlCtrl.dispose();
    _modelCtrl.dispose();
    _apiKeyCtrl.dispose();
    super.dispose();
  }

  AiConfig _draftAiConfig() => AiConfig(
        preset: _aiPreset,
        baseUrl: _baseUrlCtrl.text.trim(),
        model: _modelCtrl.text.trim(),
        apiKey: _apiKeyCtrl.text.trim(),
      );

  Future<void> _saveAiConfig({bool showMessage = true}) async {
    await widget.controller.updateAiConfig(_draftAiConfig());
    if (showMessage && mounted) {
      setState(() {
        _aiTestSuccess = true;
        _aiTestResult = 'AI 接口配置已保存到本地';
      });
    }
  }

  Future<void> _testAiConnection() async {
    final cfg = _draftAiConfig();
    if (!cfg.isConfigured) {
      setState(() {
        _aiTestSuccess = false;
        _aiTestResult = '请先填写 API Key、接口地址和模型名称';
      });
      return;
    }
    await widget.controller.updateAiConfig(cfg);
    setState(() {
      _testingAi = true;
      _aiTestResult = null;
    });
    try {
      await widget.controller.aiService.testConnection(cfg);
      if (!mounted) return;
      setState(() {
        _testingAi = false;
        _aiTestSuccess = true;
        _aiTestResult = '连接成功（${cfg.model} 响应正常）';
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _testingAi = false;
        _aiTestSuccess = false;
        _aiTestResult = e.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final controller = widget.controller;
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final p = context.palette;
        final recent = controller.recentPackets;
        final bottomInset = MediaQuery.viewInsetsOf(context).bottom;

        return DraggableScrollableSheet(
          initialChildSize: 0.82,
          minChildSize: 0.5,
          maxChildSize: 0.95,
          expand: false,
          builder: (context, scrollCtrl) {
            return Container(
              decoration: BoxDecoration(
                color: p.surface,
                borderRadius:
                    const BorderRadius.vertical(top: Radius.circular(24)),
                border: Border(top: BorderSide(color: p.border)),
              ),
              child: ListView(
                controller: scrollCtrl,
                padding: EdgeInsets.fromLTRB(20, 12, 20, 32 + bottomInset),
                children: [
                  Center(
                    child: Container(
                      width: 38,
                      height: 4,
                      margin: const EdgeInsets.only(bottom: 16),
                      decoration: BoxDecoration(
                        color: p.border,
                        borderRadius: BorderRadius.circular(99),
                      ),
                    ),
                  ),
                  Text(
                    '偏好与接口设置',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                      color: p.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 20),

                  // 1. Smart Merge Window
                  const _SectionLabel(
                    icon: LucideIcons.gitMerge,
                    title: '合并频繁称重记录',
                    subtitle: '同一成员在设定时间内多次上秤，自动合并为一条最新完整记录，避免列表刷屏',
                  ),
                  const SizedBox(height: 10),
                  HorizontalEdgeFade(
                    child: SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      padding: const EdgeInsets.only(right: 24),
                      child: Row(
                        children: _mergeOptions.map((min) {
                          final active = controller.mergeWindowMinutes == min;
                          return Padding(
                            padding: const EdgeInsets.only(right: 8),
                            child: ElasticPress(
                              onTap: () =>
                                  controller.setMergeWindowMinutes(min),
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 13,
                                  vertical: 9,
                                ),
                                decoration: BoxDecoration(
                                  color: active ? p.accent : p.surfaceSubtle,
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(
                                    color: active ? p.accent : p.border,
                                  ),
                                ),
                                child: Text(
                                  min == 0 ? '关闭' : '$min分钟',
                                  style: TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w600,
                                    color: active
                                        ? p.onAccent
                                        : p.textSecondary,
                                  ),
                                ),
                              ),
                            ),
                          );
                        }).toList(),
                      ),
                    ),
                  ),

                  const SizedBox(height: 22),

                  // 2. Theme Mode (smooth sliding capsule segmented control)
                  const _SectionLabel(
                    icon: LucideIcons.sunMoon,
                    title: '外观模式',
                  ),
                  const SizedBox(height: 10),
                  SlidingPillSegment<ThemeMode>(
                    selected: controller.themeMode,
                    onChanged: controller.setThemeMode,
                    options: const [
                      PillSegmentOption(
                        value: ThemeMode.system,
                        label: '跟随系统',
                        icon: LucideIcons.smartphone,
                      ),
                      PillSegmentOption(
                        value: ThemeMode.light,
                        label: '浅色',
                        icon: LucideIcons.sun,
                      ),
                      PillSegmentOption(
                        value: ThemeMode.dark,
                        label: '深色',
                        icon: LucideIcons.moon,
                      ),
                    ],
                  ),

                  const SizedBox(height: 20),

                  // 3. Accent Preset (4 balanced items)
                  const _SectionLabel(
                    icon: LucideIcons.palette,
                    title: '主题强调色',
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: AppAccentPreset.values.map((preset) {
                      final active = controller.accentPreset == preset;
                      final displayColor = resolveAdaptivePrimary(
                        preset.seedColor,
                        isDark: p.isDark,
                      );
                      return Expanded(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 4),
                          child: ElasticPress(
                            onTap: () => controller.setAccentPreset(preset),
                            child: Container(
                              padding: const EdgeInsets.symmetric(vertical: 11),
                              decoration: BoxDecoration(
                                color: active
                                    ? displayColor.withValues(alpha: 0.16)
                                    : p.surfaceSubtle,
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(
                                  color: active ? displayColor : p.border,
                                  width: active ? 1.5 : 1,
                                ),
                              ),
                              child: Column(
                                children: [
                                  Container(
                                    width: 18,
                                    height: 18,
                                    decoration: BoxDecoration(
                                      color: displayColor,
                                      shape: BoxShape.circle,
                                    ),
                                  ),
                                  const SizedBox(height: 6),
                                  Text(
                                    preset.label,
                                    style: TextStyle(
                                      fontSize: 12.5,
                                      fontWeight: active
                                          ? FontWeight.w700
                                          : FontWeight.w500,
                                      color: active
                                          ? displayColor
                                          : p.textSecondary,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      );
                    }).toList(),
                  ),

                  const SizedBox(height: 24),

                  // 4. AI Health Advisor Configuration (DeepSeek / OpenAI / Compatible)
                  Row(
                    children: [
                      const Expanded(
                        child: _SectionLabel(
                          icon: LucideIcons.sparkles,
                          title: 'AI 健康顾问接口',
                          subtitle: '配置 DeepSeek / OpenAI 等兼容密钥，解读不达标指标并生成调整建议（密钥仅存本机）',
                        ),
                      ),
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: controller.aiConfig.isConfigured
                              ? p.goodSoft
                              : p.surfaceSubtle,
                          borderRadius: BorderRadius.circular(99),
                        ),
                        child: Text(
                          controller.aiConfig.isConfigured ? '已配置' : '未配置',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: controller.aiConfig.isConfigured
                                ? p.good
                                : p.textMuted,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),

                  SlidingPillSegment<AiProviderPreset>(
                    selected: _aiPreset,
                    onChanged: (next) {
                      setState(() {
                        _aiPreset = next;
                        if (next != AiProviderPreset.custom) {
                          _baseUrlCtrl.text = next.defaultBaseUrl;
                          _modelCtrl.text = next.defaultModel;
                        }
                        _aiTestResult = null;
                      });
                    },
                    options: const [
                      PillSegmentOption(
                        value: AiProviderPreset.deepseek,
                        label: 'DeepSeek',
                      ),
                      PillSegmentOption(
                        value: AiProviderPreset.openai,
                        label: 'OpenAI',
                      ),
                      PillSegmentOption(
                        value: AiProviderPreset.custom,
                        label: '自定义',
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),

                  // Audit Redline #12 Secret Field: obscured monospace API key + >=44dp eye & copy actions
                  TextField(
                    controller: _apiKeyCtrl,
                    obscureText: _obscureKey,
                    enableSuggestions: false,
                    autocorrect: false,
                    style: AppTheme.monoNumeric(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w500,
                      color: p.textPrimary,
                    ),
                    decoration: InputDecoration(
                      labelText: 'API Key',
                      hintText: _aiPreset == AiProviderPreset.deepseek
                          ? 'sk-xxxxxxxxxxxxxxxx'
                          : 'sk-...',
                      suffixIcon: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          IconButton(
                            tooltip: _obscureKey ? '显示密钥' : '隐藏密钥',
                            constraints: const BoxConstraints(
                              minWidth: 44,
                              minHeight: 44,
                            ),
                            icon: Icon(
                              _obscureKey ? LucideIcons.eye : LucideIcons.eyeOff,
                              size: 18,
                              color: p.textSecondary,
                            ),
                            onPressed: () =>
                                setState(() => _obscureKey = !_obscureKey),
                          ),
                          IconButton(
                            tooltip: '复制密钥',
                            constraints: const BoxConstraints(
                              minWidth: 44,
                              minHeight: 44,
                            ),
                            icon: Icon(
                              LucideIcons.copy,
                              size: 17,
                              color: p.textSecondary,
                            ),
                            onPressed: () async {
                              final txt = _apiKeyCtrl.text.trim();
                              if (txt.isEmpty) return;
                              await Clipboard.setData(ClipboardData(text: txt));
                              if (context.mounted) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(content: Text('已复制 API Key')),
                                );
                              }
                            },
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),

                  Row(
                    children: [
                      Expanded(
                        flex: 3,
                        child: TextField(
                          controller: _baseUrlCtrl,
                          style: AppTheme.monoNumeric(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w500,
                            color: p.textPrimary,
                          ),
                          decoration: const InputDecoration(
                            labelText: 'Base URL',
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        flex: 2,
                        child: TextField(
                          controller: _modelCtrl,
                          style: AppTheme.monoNumeric(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w500,
                            color: p.textPrimary,
                          ),
                          decoration: const InputDecoration(
                            labelText: '模型名称',
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),

                  Row(
                    children: [
                      Expanded(
                        child: SizedBox(
                          height: 44,
                          child: OutlinedButton(
                            onPressed: _testingAi ? null : _testAiConnection,
                            style: OutlinedButton.styleFrom(
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                            ),
                            child: AnimatedSwitcher(
                              duration: const Duration(milliseconds: 180),
                              child: _testingAi
                                  ? SizedBox(
                                      width: 18,
                                      height: 18,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                        color: p.adaptiveAccent,
                                      ),
                                    )
                                  : const Text('测试连接'),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: SizedBox(
                          height: 44,
                          child: FilledButton(
                            onPressed: () => _saveAiConfig(showMessage: true),
                            style: FilledButton.styleFrom(
                              backgroundColor: p.accent,
                              foregroundColor: p.onAccent,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                            ),
                            child: const Text('保存 AI 配置'),
                          ),
                        ),
                      ),
                    ],
                  ),

                  if (_aiTestResult != null) ...[
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Icon(
                          _aiTestSuccess
                              ? LucideIcons.circleCheck
                              : LucideIcons.circleAlert,
                          size: 15,
                          color: _aiTestSuccess ? p.good : p.danger,
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            _aiTestResult!,
                            style: TextStyle(
                              fontSize: 12.5,
                              color: _aiTestSuccess ? p.good : p.danger,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],

                  const SizedBox(height: 24),

                  // 5. Data Export
                  const _SectionLabel(
                    icon: LucideIcons.download,
                    title: '数据备份与导出',
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: () async {
                            final csv = await controller.db
                                .exportUserCsv(controller.activeUser);
                            await Clipboard.setData(ClipboardData(text: csv));
                            if (context.mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                  content: Text('已复制当前成员 CSV 数据到剪贴板'),
                                ),
                              );
                            }
                          },
                          icon: const Icon(LucideIcons.fileSpreadsheet, size: 17),
                          label: const Text('复制 CSV'),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: () async {
                            final json = await controller.db.exportAllJson();
                            await Clipboard.setData(ClipboardData(text: json));
                            if (context.mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                  content: Text('已复制全量 JSON 备份到剪贴板'),
                                ),
                              );
                            }
                          },
                          icon: const Icon(LucideIcons.braces, size: 17),
                          label: const Text('复制 JSON'),
                        ),
                      ),
                    ],
                  ),

                  const SizedBox(height: 22),

                  // 6. BLE Raw Diagnostics
                  Row(
                    children: [
                      const Expanded(
                        child: _SectionLabel(
                          icon: LucideIcons.radio,
                          title: '蓝牙抓包诊断',
                        ),
                      ),
                      TextButton(
                        onPressed: controller.clearDiagnosticPackets,
                        style: TextButton.styleFrom(
                          padding: const EdgeInsets.symmetric(horizontal: 10),
                          minimumSize: const Size(44, 40),
                        ),
                        child: const Text('清空'),
                      ),
                      TextButton.icon(
                        onPressed: () => controller.ble.startScanning(),
                        style: TextButton.styleFrom(
                          padding: const EdgeInsets.symmetric(horizontal: 10),
                          minimumSize: const Size(44, 40),
                        ),
                        icon: const Icon(LucideIcons.refreshCw, size: 15),
                        label: const Text('重启'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: p.surfaceSubtle,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: p.border),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              '状态：${_bleStatusText(controller.bleStatus)}',
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                                color: p.textPrimary,
                              ),
                            ),
                            Text(
                              '真实新帧 ${controller.totalPacketCount} 包',
                              style: AppTheme.monoNumeric(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w500,
                                color: p.textMuted,
                              ),
                            ),
                          ],
                        ),
                        if (controller.bleError != null) ...[
                          const SizedBox(height: 6),
                          Text(
                            controller.bleError!,
                            style: TextStyle(fontSize: 12.5, color: p.danger),
                          ),
                        ],
                        const SizedBox(height: 10),
                        if (recent.isEmpty)
                          Text(
                            '暂未捕获到新的 0x181B 广播帧。轻踩唤醒小米体脂秤 2 即可在此看到实时十六进制帧。',
                            style: TextStyle(fontSize: 12.5, color: p.textMuted),
                          )
                        else
                          ...recent.take(5).map((pkt) {
                            final flags = [
                              pkt.isStabilized ? '稳定' : '波动',
                              if (pkt.hasImpedance) '${pkt.impedance}Ω',
                              if (pkt.weightRemoved) '离秤',
                            ].join('·');
                            final ts =
                                DateFormat('HH:mm:ss').format(pkt.receivedAt);
                            return Padding(
                              padding: const EdgeInsets.only(bottom: 8),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Expanded(
                                        child: FittedBox(
                                          fit: BoxFit.scaleDown,
                                          alignment: Alignment.centerLeft,
                                          child: Text(
                                            '[$ts] ${pkt.weightKg.toStringAsFixed(2)}kg ($flags)',
                                            maxLines: 1,
                                            style: AppTheme.monoNumeric(
                                              fontSize: 11.5,
                                              fontWeight: FontWeight.w600,
                                              color: p.textPrimary,
                                            ),
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      Text(
                                        '${pkt.rssi} dBm',
                                        maxLines: 1,
                                        style: AppTheme.monoNumeric(
                                          fontSize: 11,
                                          fontWeight: FontWeight.w500,
                                          color: p.textMuted,
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 2),
                                  FittedBox(
                                    fit: BoxFit.scaleDown,
                                    alignment: Alignment.centerLeft,
                                    child: Text(
                                      pkt.rawHex,
                                      maxLines: 1,
                                      style: TextStyle(
                                        fontSize: 10.5,
                                        fontFamily: 'monospace',
                                        color: p.textMuted,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            );
                          }),
                      ],
                    ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  String _bleStatusText(BleScannerStatus status) {
    return switch (status) {
      BleScannerStatus.scanning => '监听中',
      BleScannerStatus.bluetoothOff => '系统蓝牙关闭',
      BleScannerStatus.permissionDenied => '缺少蓝牙权限',
      BleScannerStatus.requestingPermission => '申请权限中',
      BleScannerStatus.error => '初始化异常',
      BleScannerStatus.idle => '待机',
    };
  }
}

class _SectionLabel extends StatelessWidget {
  const _SectionLabel({
    required this.icon,
    required this.title,
    this.subtitle,
  });

  final IconData icon;
  final String title;
  final String? subtitle;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(icon, size: 16, color: p.adaptiveAccent),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 14.5,
                  fontWeight: FontWeight.w700,
                  color: p.textPrimary,
                ),
              ),
            ),
          ],
        ),
        if (subtitle != null) ...[
          const SizedBox(height: 4),
          Text(
            subtitle!,
            style: TextStyle(fontSize: 12.5, color: p.textMuted, height: 1.4),
          ),
        ],
      ],
    );
  }
}
