import 'dart:convert';
import 'dart:io';

import '../models/body_metrics.dart';
import '../models/measurement_record.dart';
import '../models/user_profile.dart';

enum AiProviderPreset {
  deepseek(
    label: 'DeepSeek',
    defaultBaseUrl: 'https://api.deepseek.com/v1',
    defaultModel: 'deepseek-chat',
  ),
  openai(
    label: 'OpenAI',
    defaultBaseUrl: 'https://api.openai.com/v1',
    defaultModel: 'gpt-4o-mini',
  ),
  custom(
    label: '自定义兼容',
    defaultBaseUrl: 'https://api.deepseek.com/v1',
    defaultModel: 'deepseek-chat',
  );

  const AiProviderPreset({
    required this.label,
    required this.defaultBaseUrl,
    required this.defaultModel,
  });

  final String label;
  final String defaultBaseUrl;
  final String defaultModel;
}

class AiConfig {
  const AiConfig({
    this.preset = AiProviderPreset.deepseek,
    this.baseUrl = 'https://api.deepseek.com/v1',
    this.model = 'deepseek-chat',
    this.apiKey = '',
  });

  final AiProviderPreset preset;
  final String baseUrl;
  final String model;
  final String apiKey;

  bool get isConfigured =>
      apiKey.trim().isNotEmpty &&
      baseUrl.trim().isNotEmpty &&
      model.trim().isNotEmpty;

  AiConfig copyWith({
    AiProviderPreset? preset,
    String? baseUrl,
    String? model,
    String? apiKey,
  }) {
    return AiConfig(
      preset: preset ?? this.preset,
      baseUrl: baseUrl ?? this.baseUrl,
      model: model ?? this.model,
      apiKey: apiKey ?? this.apiKey,
    );
  }
}

class AiIndicatorAdvice {
  const AiIndicatorAdvice({
    required this.metric,
    required this.analysis,
    required this.action,
  });

  final String metric;
  final String analysis;
  final String action;
}

class AiHealthReport {
  const AiHealthReport({
    required this.summary,
    required this.dailyKcal,
    required this.dailyWater,
    required this.indicators,
    required this.dietTips,
    required this.exerciseTips,
    required this.stageGoal,
    required this.rawFallbackText,
    required this.generatedAt,
    required this.modelName,
    this.wasTruncatedRecovered = false,
  });

  final String summary;
  final String dailyKcal;
  final String dailyWater;
  final List<AiIndicatorAdvice> indicators;
  final List<String> dietTips;
  final List<String> exerciseTips;
  final String stageGoal;
  final String rawFallbackText;
  final DateTime generatedAt;
  final String modelName;
  final bool wasTruncatedRecovered;

  bool get isStructured =>
      summary.isNotEmpty ||
      indicators.isNotEmpty ||
      dietTips.isNotEmpty ||
      exerciseTips.isNotEmpty ||
      stageGoal.isNotEmpty;

  /// Builds a clean plain-text copy of the advice for clipboard sharing.
  String toPlainText() {
    if (!isStructured) return rawFallbackText;
    final buf = StringBuffer();
    if (summary.isNotEmpty) {
      buf.writeln('【核心评估】\n$summary\n');
    }
    if (dailyKcal.isNotEmpty || dailyWater.isNotEmpty) {
      buf.writeln(
        '【每日参考】${dailyKcal.isNotEmpty ? '热量 $dailyKcal' : ''}'
        '${dailyKcal.isNotEmpty && dailyWater.isNotEmpty ? ' · ' : ''}'
        '${dailyWater.isNotEmpty ? '饮水 $dailyWater' : ''}\n',
      );
    }
    if (indicators.isNotEmpty) {
      buf.writeln('【重点指标解读】');
      for (final item in indicators) {
        buf.writeln('• ${item.metric}：${item.analysis}');
        if (item.action.isNotEmpty) buf.writeln('  建议：${item.action}');
      }
      buf.writeln();
    }
    if (dietTips.isNotEmpty) {
      buf.writeln('【饮食调整建议】');
      for (var i = 0; i < dietTips.length; i++) {
        buf.writeln('${i + 1}. ${dietTips[i]}');
      }
      buf.writeln();
    }
    if (exerciseTips.isNotEmpty) {
      buf.writeln('【运动与作息建议】');
      for (var i = 0; i < exerciseTips.length; i++) {
        buf.writeln('${i + 1}. ${exerciseTips[i]}');
      }
      buf.writeln();
    }
    if (stageGoal.isNotEmpty) {
      buf.writeln('【阶段小目标】\n$stageGoal');
    }
    return buf.toString().trim();
  }
}

/// Zero-dependency OpenAI-compatible HTTP client (works with DeepSeek, OpenAI,
/// SiliconFlow, Volcano Engine, Ollama, etc.) using Dart's built-in `dart:io`.
class AiAdvisorService {
  const AiAdvisorService();

  Uri _chatCompletionsUri(String rawBaseUrl) {
    var trimmed = rawBaseUrl.trim();
    while (trimmed.endsWith('/')) {
      trimmed = trimmed.substring(0, trimmed.length - 1);
    }
    if (trimmed.endsWith('/chat/completions')) {
      return Uri.parse(trimmed);
    }
    return Uri.parse('$trimmed/chat/completions');
  }

  Future<String> _postChat({
    required AiConfig config,
    required List<Map<String, String>> messages,
    double temperature = 0.45,
    int maxTokens = 3072,
    bool jsonMode = false,
  }) async {
    if (!config.isConfigured) {
      throw Exception('请先在设置中填写 API Key、接口地址和模型名称');
    }

    final uri = _chatCompletionsUri(config.baseUrl);
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 15);

    try {
      final request = await client.postUrl(uri);
      request.headers.set(
        HttpHeaders.contentTypeHeader,
        'application/json; charset=utf-8',
      );
      request.headers.set(
        HttpHeaders.authorizationHeader,
        'Bearer ${config.apiKey.trim()}',
      );

      final body = <String, Object>{
        'model': config.model.trim(),
        'messages': messages,
        'temperature': temperature,
        'max_tokens': maxTokens,
        if (jsonMode) 'response_format': {'type': 'json_object'},
      };

      final encoded = utf8.encode(jsonEncode(body));
      request.contentLength = encoded.length;
      request.add(encoded);

      final response =
          await request.close().timeout(const Duration(seconds: 60));
      final respBody = await response.transform(utf8.decoder).join();

      if (response.statusCode < 200 || response.statusCode >= 300) {
        String errMsg = 'HTTP ${response.statusCode}';
        try {
          final parsed = jsonDecode(respBody);
          if (parsed is Map && parsed['error'] is Map) {
            errMsg = '${parsed['error']['message'] ?? errMsg}';
          }
        } catch (_) {}
        throw Exception('接口请求失败：$errMsg');
      }

      final decoded = jsonDecode(respBody) as Map<String, dynamic>;
      final choices = decoded['choices'] as List<dynamic>?;
      if (choices == null || choices.isEmpty) {
        throw Exception('模型未返回有效内容');
      }
      final message = choices.first['message'] as Map<String, dynamic>?;
      final content = (message?['content'] as String?)?.trim() ?? '';
      if (content.isEmpty) {
        throw Exception('模型返回内容为空');
      }
      return content;
    } on SocketException catch (e) {
      throw Exception('网络连接失败，请检查网络或接口地址（${e.message}）');
    } finally {
      client.close(force: true);
    }
  }

  /// Lightweight connectivity check for Settings screen.
  Future<String> testConnection(AiConfig config) async {
    final reply = await _postChat(
      config: config,
      messages: const [
        {'role': 'user', 'content': '请只回复两个字：正常'},
      ],
      temperature: 0.0,
      maxTokens: 16,
    );
    return reply;
  }

  /// Generates structured, actionable health adjustment advice from body metrics.
  Future<AiHealthReport> analyzeHealth({
    required AiConfig config,
    required UserProfile user,
    required BodyMetrics latestMetrics,
    required List<MeasurementRecord> recentHistory,
    required WeightUnit unit,
    required String userQuestion,
  }) async {
    final unitStr = unit == WeightUnit.jin ? '斤' : 'kg';
    String fmtW(double kg) => unit == WeightUnit.jin
        ? (kg * 2).toStringAsFixed(1)
        : kg.toStringAsFixed(2);

    final abnormal = latestMetrics.abnormalItems;
    final abnormalText = abnormal.isEmpty
        ? '当前核心指标均在标准范围内'
        : abnormal
            .map((a) => '${a.name}: ${a.valueText} (${a.bandLabel})')
            .join('；');

    final trendSummary = recentHistory.take(7).map((r) {
      final d = '${r.recordedAt.month}/${r.recordedAt.day}';
      return '$d ${fmtW(r.weightKg)}$unitStr';
    }).join(' -> ');

    const systemPrompt = '''
你是一位专业、克制且注重科学循证的体成分管理与运动营养顾问。
请基于用户小米体脂秤 2 (XMTZC05HM) 的真实测量数据，用简洁有力的简体中文给出具体可执行建议。
请严格输出一个完整、合法的 JSON 对象（不要用 Markdown 代码块包裹，不要输出多余文字），每条建议精炼在 35~75 字以内，确保 JSON 完整闭合：
{
  "summary": "2句话以内的整体评估，直击最核心改善重点",
  "daily_kcal": "仅写简洁数值区间，如 1700~1900 kcal（严禁附加括号说明）",
  "daily_water": "仅写简洁数值区间，如 2.2~2.5 L（严禁附加括号说明）",
  "indicators": [
    {"metric": "指标名", "analysis": "简明成因与影响", "action": "一句可执行调整方向"}
  ],
  "diet_tips": ["饮食建议1", "饮食建议2", "饮食建议3"],
  "exercise_tips": ["运动或作息建议1", "运动或作息建议2", "运动或作息建议3"],
  "stage_goal": "未来 2~4 周温和可行的阶段小目标"
}
注意：如果部分体脂项未测，仅基于已有数据客观分析；不提供医疗诊断或处方。
''';

    final userPrompt = '''
【用户档案】
性别：${user.sexLabel}，年龄：${user.age} 岁，身高：${user.heightCm.toStringAsFixed(0)} cm
目标体重：${fmtW(user.effectiveTargetWeightKg)} $unitStr（健康理想区间：${fmtW(user.recommendedTarget.minHealthyKg)}–${fmtW(user.recommendedTarget.maxHealthyKg)} $unitStr）

【最新体成分数据】
体重：${fmtW(latestMetrics.weightKg)} $unitStr
BMI：${latestMetrics.bmi.toStringAsFixed(1)}（${latestMetrics.bmiBand.label}）
体脂率：${latestMetrics.fatPercentage != null ? '${latestMetrics.fatPercentage!.toStringAsFixed(1)}%（${latestMetrics.fatBand?.label}）' : '未测（未赤脚）'}
肌肉量：${latestMetrics.muscleMassKg != null ? '${fmtW(latestMetrics.muscleMassKg!)} $unitStr（${latestMetrics.muscleBand?.label}）' : '未测'}
水分率：${latestMetrics.waterPercentage != null ? '${latestMetrics.waterPercentage!.toStringAsFixed(1)}%（${latestMetrics.waterBand?.label}）' : '未测'}
内脏脂肪：${latestMetrics.visceralFat.toStringAsFixed(1)} 级（${latestMetrics.visceralFatBand.label}）
骨量：${latestMetrics.boneMassKg != null ? '${latestMetrics.boneMassKg!.toStringAsFixed(2)} kg（${latestMetrics.boneBand?.label}）' : '未测'}
蛋白质：${latestMetrics.proteinPercentage != null ? '${latestMetrics.proteinPercentage!.toStringAsFixed(1)}%（${latestMetrics.proteinBand?.label}）' : '未测'}
基础代谢：${latestMetrics.bmr} kcal（${latestMetrics.bmrBand.label}）
待关注指标：$abnormalText

【近期体重记录】
${trendSummary.isEmpty ? '仅当前 1 次记录' : trendSummary}

【用户提问】
$userQuestion
''';

    String raw;
    try {
      raw = await _postChat(
        config: config,
        messages: [
          {'role': 'system', 'content': systemPrompt},
          {'role': 'user', 'content': userPrompt},
        ],
        maxTokens: 3072,
        jsonMode: true,
      );
    } catch (e) {
      if (e.toString().contains('response_format') ||
          e.toString().contains('400')) {
        raw = await _postChat(
          config: config,
          messages: [
            {'role': 'system', 'content': systemPrompt},
            {'role': 'user', 'content': userPrompt},
          ],
          maxTokens: 3072,
          jsonMode: false,
        );
      } else {
        rethrow;
      }
    }

    return parseReport(raw, config.model);
  }

  /// Resilient 3-tier parser:
  /// 1. Strict JSON decode
  /// 2. Partial/truncated JSON field recovery (never exposes raw JSON braces/quotes)
  /// 3. Clean prose fallback
  static AiHealthReport parseReport(String raw, String modelName) {
    final now = DateTime.now();
    var cleaned = raw.trim();
    if (cleaned.startsWith('```')) {
      cleaned = cleaned.replaceFirst(RegExp(r'^```[a-zA-Z]*\n?'), '');
      cleaned = cleaned.replaceFirst(RegExp(r'\n?```$'), '');
    }

    // Tier 1: Strict JSON
    try {
      var candidate = cleaned;
      final start = candidate.indexOf('{');
      final end = candidate.lastIndexOf('}');
      if (start >= 0 && end > start) {
        candidate = candidate.substring(start, end + 1);
      }
      final map = jsonDecode(candidate) as Map<String, dynamic>;
      return _fromMap(map, raw, modelName, now, recovered: false);
    } catch (_) {
      // Fall through to Tier 2 recovery
    }

    // Tier 2: Resilient recovery for truncated or malformed JSON responses
    if (cleaned.contains('"summary"') ||
        cleaned.contains('"diet_tips"') ||
        cleaned.contains('"exercise_tips"') ||
        cleaned.contains('"indicators"')) {
      String extractStringField(String key) {
        final match = RegExp(
          '"$key"\\s*:\\s*"((?:[^"\\\\]|\\\\.)*)"',
          dotAll: true,
        ).firstMatch(cleaned);
        if (match == null) return '';
        return _unescapeJsonString(match.group(1) ?? '');
      }

      List<String> extractStringArray(String key) {
        final startMatch =
            RegExp('"$key"\\s*:\\s*\\[').firstMatch(cleaned);
        if (startMatch == null) return const [];
        final rest = cleaned.substring(startMatch.end);
        // Stop at the closing bracket of this array if present; otherwise parse all completed strings
        final endIdx = _findMatchingBracket(rest);
        final slice = endIdx >= 0 ? rest.substring(0, endIdx) : rest;
        final items = <String>[];
        for (final m in RegExp(
          '"((?:[^"\\\\]|\\\\.)+)"',
          dotAll: true,
        ).allMatches(slice)) {
          final text = _unescapeJsonString(m.group(1) ?? '').trim();
          if (text.isNotEmpty) items.add(text);
        }
        return items;
      }

      List<AiIndicatorAdvice> extractIndicators() {
        final startMatch =
            RegExp('"indicators"\\s*:\\s*\\[').firstMatch(cleaned);
        if (startMatch == null) return const [];
        final rest = cleaned.substring(startMatch.end);
        final endIdx = _findMatchingBracket(rest);
        final slice = endIdx >= 0 ? rest.substring(0, endIdx) : rest;
        final list = <AiIndicatorAdvice>[];
        for (final objMatch in RegExp(
          r'\{[^{}]+\}',
          dotAll: true,
        ).allMatches(slice)) {
          try {
            final obj = jsonDecode(objMatch.group(0)!) as Map<String, dynamic>;
            final metric = (obj['metric'] as String?)?.trim() ?? '';
            final analysis = (obj['analysis'] as String?)?.trim() ?? '';
            final action = (obj['action'] as String?)?.trim() ?? '';
            if (metric.isNotEmpty && (analysis.isNotEmpty || action.isNotEmpty)) {
              list.add(
                AiIndicatorAdvice(
                  metric: metric,
                  analysis: analysis,
                  action: action,
                ),
              );
            }
          } catch (_) {}
        }
        return list;
      }

      final recovered = AiHealthReport(
        summary: extractStringField('summary'),
        dailyKcal: extractStringField('daily_kcal'),
        dailyWater: extractStringField('daily_water'),
        indicators: extractIndicators(),
        dietTips: extractStringArray('diet_tips'),
        exerciseTips: extractStringArray('exercise_tips'),
        stageGoal: extractStringField('stage_goal'),
        rawFallbackText: cleaned,
        generatedAt: now,
        modelName: modelName,
        wasTruncatedRecovered: true,
      );
      if (recovered.isStructured) {
        return recovered;
      }
    }

    // Tier 3: Clean natural prose fallback (strip markdown bold/header noise)
    final prose = cleaned
        .replaceAll(RegExp(r'\*\*(.+?)\*\*'), r'$1')
        .replaceAll(RegExp(r'^#+\s*', multiLine: true), '')
        .trim();

    return AiHealthReport(
      summary: '',
      dailyKcal: '',
      dailyWater: '',
      indicators: const [],
      dietTips: const [],
      exerciseTips: const [],
      stageGoal: '',
      rawFallbackText: prose,
      generatedAt: now,
      modelName: modelName,
    );
  }

  static AiHealthReport _fromMap(
    Map<String, dynamic> map,
    String raw,
    String modelName,
    DateTime now, {
    required bool recovered,
  }) {
    final summary = (map['summary'] as String?)?.trim() ?? '';
    final dailyKcal = (map['daily_kcal'] as String?)?.trim() ?? '';
    final dailyWater = (map['daily_water'] as String?)?.trim() ?? '';
    final stageGoal = (map['stage_goal'] as String?)?.trim() ?? '';

    final indicatorsRaw = (map['indicators'] as List<dynamic>?) ?? const [];
    final indicators = indicatorsRaw
        .whereType<Map<String, dynamic>>()
        .map(
          (e) => AiIndicatorAdvice(
            metric: (e['metric'] as String?)?.trim() ?? '指标',
            analysis: (e['analysis'] as String?)?.trim() ?? '',
            action: (e['action'] as String?)?.trim() ?? '',
          ),
        )
        .where((e) => e.analysis.isNotEmpty || e.action.isNotEmpty)
        .toList();

    List<String> strList(Object? v) => (v is List)
        ? v.map((e) => e.toString().trim()).where((s) => s.isNotEmpty).toList()
        : const [];

    return AiHealthReport(
      summary: summary,
      dailyKcal: dailyKcal,
      dailyWater: dailyWater,
      indicators: indicators,
      dietTips: strList(map['diet_tips']),
      exerciseTips: strList(map['exercise_tips']),
      stageGoal: stageGoal,
      rawFallbackText: raw,
      generatedAt: now,
      modelName: modelName,
      wasTruncatedRecovered: recovered,
    );
  }

  static String _unescapeJsonString(String s) {
    try {
      return jsonDecode('"$s"') as String;
    } catch (_) {
      return s
          .replaceAll(r'\n', '\n')
          .replaceAll(r'\"', '"')
          .replaceAll(r'\\', '\\');
    }
  }

  static int _findMatchingBracket(String text) {
    var depth = 1;
    var inStr = false;
    var escaped = false;
    for (var i = 0; i < text.length; i++) {
      final ch = text[i];
      if (escaped) {
        escaped = false;
        continue;
      }
      if (ch == r'\' && inStr) {
        escaped = true;
        continue;
      }
      if (ch == '"') {
        inStr = !inStr;
        continue;
      }
      if (inStr) continue;
      if (ch == '[') {
        depth++;
      } else if (ch == ']') {
        depth--;
        if (depth == 0) return i;
      }
    }
    return -1;
  }
}
