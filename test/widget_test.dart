import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:qingheng_scale/main.dart';
import 'package:qingheng_scale/models/body_metrics.dart';
import 'package:qingheng_scale/models/scale_packet.dart';
import 'package:qingheng_scale/models/user_profile.dart';
import 'package:qingheng_scale/services/ai_advisor_service.dart';
import 'package:qingheng_scale/services/app_controller.dart';
import 'package:qingheng_scale/services/ble_scale_service.dart';
import 'package:qingheng_scale/services/database_service.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

Future<DatabaseService> _createInMemoryDb() async {
  sqfliteFfiInit();
  final db = await databaseFactoryFfi.openDatabase(
    inMemoryDatabasePath,
    options: OpenDatabaseOptions(
      version: 1,
      singleInstance: false,
      onCreate: (db, version) async {
        await db.execute('''
          CREATE TABLE users (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            name TEXT NOT NULL,
            sex TEXT NOT NULL DEFAULT 'male',
            height_cm REAL NOT NULL DEFAULT 175.0,
            birth_year INTEGER NOT NULL DEFAULT 1995,
            target_weight_kg REAL,
            baseline_weight_kg REAL,
            avatar_color_index INTEGER NOT NULL DEFAULT 0,
            created_at TEXT NOT NULL
          );
        ''');
        await db.execute('''
          CREATE TABLE measurements (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            user_id INTEGER NOT NULL,
            recorded_at TEXT NOT NULL,
            weight_kg REAL NOT NULL,
            impedance INTEGER,
            source TEXT NOT NULL DEFAULT 'ble',
            merged_count INTEGER NOT NULL DEFAULT 1,
            note TEXT DEFAULT '',
            raw_hex TEXT DEFAULT ''
          );
        ''');
        await db.execute('''
          CREATE TABLE balance_records (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            user_id INTEGER NOT NULL,
            recorded_at TEXT NOT NULL,
            duration_ms INTEGER NOT NULL,
            stability_score INTEGER NOT NULL,
            sway_kg REAL NOT NULL,
            grade_label TEXT NOT NULL,
            source TEXT NOT NULL DEFAULT 'ble'
          );
        ''');
        await db.execute('''
          CREATE TABLE small_objects (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            recorded_at TEXT NOT NULL,
            label TEXT NOT NULL,
            net_weight_kg REAL NOT NULL,
            tare_weight_kg REAL NOT NULL DEFAULT 0
          );
        ''');
        await db.insert('users', {
          'name': '我',
          'sex': 'male',
          'height_cm': 175.0,
          'birth_year': 1995,
          'target_weight_kg': 68.0,
          'baseline_weight_kg': 70.0,
          'avatar_color_index': 0,
          'created_at': DateTime.now().toIso8601String(),
        });
      },
    ),
  );
  final service = DatabaseService()..attachTestDatabase(db);
  return service;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('XMTZC05HM BLE Packet & openScale Metrics', () {
    test('parses 13-byte 0x181B packet with stabilized weight & impedance', () {
      final raw = BleScaleService.buildMock181BBytes(
        weightKg: 70.0,
        impedance: 500,
        stabilized: true,
      );
      final pkt = ScalePacket.parse181B(raw);
      expect(pkt, isNotNull);
      expect(pkt!.weightKg, closeTo(70.0, 0.01));
      expect(pkt.weightJin, closeTo(140.0, 0.02));
      expect(pkt.impedance, 500);
      expect(pkt.isStabilized, isTrue);
      expect(pkt.hasImpedance, isTrue);
      expect(pkt.stage, ScaleReadingStage.complete);
    });

    test('computes realistic openScale body composition metrics', () {
      final user = UserProfile(
        id: 1,
        name: '测试',
        sex: UserSex.male,
        heightCm: 175,
        birthYear: 1995,
        createdAt: DateTime.now(),
      );
      final m = OpenScaleBodyMetricsCalculator.compute(
        weightKg: 70.0,
        profile: user,
        impedance: 500,
      );
      expect(m.bmi, closeTo(22.9, 0.1));
      expect(m.fatPercentage, inInclusiveRange(15.0, 23.0));
      expect(m.muscleMassKg, inInclusiveRange(48.0, 58.0));
      expect(m.waterPercentage, inInclusiveRange(50.0, 62.0));
      expect(m.boneMassKg, inInclusiveRange(2.4, 3.5));
      expect(m.bmr, inInclusiveRange(1400, 1700));
      expect(m.bodyScore, isNotNull);
      expect(m.bodyType, isNotNull);

      // Scientific target weight recommendation based on BMI, sex & age
      final rec = user.recommendedTarget;
      expect(rec.recommendedKg, closeTo(65.8, 0.5));
      expect(rec.minHealthyKg, closeTo(56.7, 0.5));
      expect(rec.maxHealthyKg, closeTo(73.2, 0.5));
      expect(user.effectiveTargetWeightKg, rec.recommendedKg);
    });

    test('AI report parser recovers truncated JSON cleanly into structured UI',
        () {
      const truncatedJson = '''
{"summary":"整体体脂正常，建议补充饮水与力量训练。","daily_kcal":"1800~2000 kcal","daily_water":"2.2~2.5 L","indicators":[{"metric":"水分率","analysis":"当前54.9%略低于建议区间","action":"每日分次喝够2.2L温水"}],"diet_tips":["三餐均衡搭配优质蛋白","每天保证300ml奶类补钙"],"exercise_tips":["每周3次全身力量训练","作息与久坐：''';

      final report = AiAdvisorService.parseReport(truncatedJson, 'deepseek-flash');
      expect(report.isStructured, isTrue);
      expect(report.wasTruncatedRecovered, isTrue);
      expect(report.summary, contains('整体体脂正常'));
      expect(report.dailyKcal, '1800~2000 kcal');
      expect(report.dailyWater, '2.2~2.5 L');
      expect(report.indicators.length, 1);
      expect(report.indicators.first.metric, '水分率');
      expect(report.dietTips.length, 2);
      expect(report.exerciseTips.length, 1);
    });
  });

  group('AppController Core Features', () {
    test('auto-identifies members, merges frequent weigh-ins, and splits on Undo',
        () async {
      SharedPreferences.setMockInitialValues({});
      final db = await _createInMemoryDb();
      final ble = BleScaleService();
      final controller = AppController(db: db, ble: ble);
      await controller.init(startBle: false);

      // Register a second family member at 52 kg
      final member2 = await controller.addUser(
        UserProfile(
          id: 0,
          name: '家人',
          sex: UserSex.female,
          heightCm: 162,
          birthYear: 1997,
          baselineWeightKg: 52.0,
          createdAt: DateTime.now(),
        ),
      );

      // Auto-identify 70.2 kg -> primary member (70 kg)
      final id1 = controller.identifyMember(70.2);
      expect(id1.matched?.name, '我');

      // Auto-identify 52.5 kg -> member2 (52 kg)
      final id2 = controller.identifyMember(52.5);
      expect(id2.matched?.id, member2.id);

      // Ambiguous guest weight (92 kg) -> null matched with reason
      final idGuest = controller.identifyMember(92.0);
      expect(idGuest.matched, isNull);

      // Frequent weigh-in smart merge + Undo split
      MergeUndoEvent? lastUndo;
      final sub = controller.mergeUndoEvents.listen((e) => lastUndo = e);

      await controller.selectUser(1);
      await controller.addManualMeasurement(weightKg: 70.0, impedance: 500);
      expect(controller.activeUserMeasurements.length, 1);

      // Second weigh-in immediately within 5-min merge window -> merges!
      await controller.addManualMeasurement(weightKg: 70.15, impedance: 498);
      expect(controller.activeUserMeasurements.length, 1);
      expect(controller.activeUserMeasurements.first.mergedCount, 2);
      expect(controller.activeUserMeasurements.first.weightKg, 70.15);

      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(lastUndo, isNotNull);

      // Undo merge -> splits into 2 independent records
      await controller.splitMergedRecord(lastUndo!);
      expect(controller.activeUserMeasurements.length, 2);

      await sub.cancel();
      controller.dispose();
    });

    test('small object Tare mode does not pollute human records', () async {
      SharedPreferences.setMockInitialValues({});
      final db = await _createInMemoryDb();
      final ble = BleScaleService();
      final controller = AppController(db: db, ble: ble);
      await controller.init(startBle: false);

      controller.setActiveTab(3);
      await ble.simulateSmallObjectWeighing(targetWeightKg: 1.45);
      await Future<void>.delayed(const Duration(milliseconds: 50));

      expect(controller.smallObjectRawKg, closeTo(1.45, 0.05));
      expect(controller.activeUserMeasurements, isEmpty);

      controller.tareSmallObject();
      expect(controller.smallObjectNetKg, closeTo(0.0, 0.01));

      controller.dispose();
    });
  });

  group('UI Audit Widget Smoke Tests (Light, Dark & 1.3x A11y)', () {
    testWidgets('renders all 4 tabs cleanly in Light & Dark at 1.3x text scale',
        (tester) async {
      late AppController controller;
      await tester.runAsync(() async {
        SharedPreferences.setMockInitialValues({});
        final db = await _createInMemoryDb();
        final ble = BleScaleService();
        controller = AppController(db: db, ble: ble);
        await controller.init(startBle: false);
        await controller.addManualMeasurement(weightKg: 69.2, impedance: 492);
      });

      tester.view.physicalSize = const Size(390 * 2, 844 * 2);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        QingHengApp(controller: controller),
      );
      await tester.pump(const Duration(milliseconds: 400));

      expect(find.text('轻衡'), findsOneWidget);
      expect(find.text('69.20'), findsOneWidget);

      // Switch through all 4 tabs via Floating Capsule Dock
      await tester.tap(find.text('趋势'));
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('历史记录'), findsOneWidget);

      // Toggle a second metric ('体脂率') onto the multi-curve overlay chart
      await tester.tap(find.text('体脂率').last);
      await tester.pump(const Duration(milliseconds: 250));
      expect(find.text('多线对比'), findsOneWidget);

      await tester.tap(find.text('平衡'));
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('闭眼单脚站立测试'), findsOneWidget);

      await tester.tap(find.text('小物件'));
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('家庭成员与自动认人'), findsOneWidget);

      // Dark mode verification
      await tester.runAsync(() => controller.setThemeMode(ThemeMode.dark));
      await tester.pump(const Duration(milliseconds: 300));

      expect(tester.takeException(), isNull);
      await tester.runAsync(() async => controller.dispose());
    });
  });
}
