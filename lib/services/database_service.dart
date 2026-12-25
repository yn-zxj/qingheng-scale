import 'dart:convert';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqflite/sqflite.dart';

import '../models/body_metrics.dart';
import '../models/measurement_record.dart';
import '../models/user_profile.dart';

class DatabaseService {
  Database? _db;

  Future<Database> get database async {
    if (_db != null) return _db!;
    _db = await _open();
    return _db!;
  }

  Future<Database> _open() async {
    final dir = await getApplicationDocumentsDirectory();
    final dbPath = p.join(dir.path, 'qingheng_scale.db');
    return openDatabase(
      dbPath,
      version: 1,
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
            raw_hex TEXT DEFAULT '',
            FOREIGN KEY (user_id) REFERENCES users (id) ON DELETE CASCADE
          );
        ''');

        await db.execute('''
          CREATE INDEX idx_measurements_user_time
          ON measurements (user_id, recorded_at DESC);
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
            source TEXT NOT NULL DEFAULT 'ble',
            FOREIGN KEY (user_id) REFERENCES users (id) ON DELETE CASCADE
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

        // Seed one default primary member (target_weight_kg = null -> auto BMI recommendation)
        await db.insert('users', {
          'name': '我',
          'sex': 'male',
          'height_cm': 175.0,
          'birth_year': 1995,
          'target_weight_kg': null,
          'baseline_weight_kg': 70.0,
          'avatar_color_index': 0,
          'created_at': DateTime.now().toIso8601String(),
        });
      },
    );
  }

  /// Test helper for injecting an in-memory FFI database.
  void attachTestDatabase(Database db) {
    _db = db;
  }

  // --- Users ---
  Future<List<UserProfile>> getUsers() async {
    final db = await database;
    final rows = await db.query('users', orderBy: 'id ASC');
    return rows.map(UserProfile.fromMap).toList();
  }

  Future<UserProfile> insertUser(UserProfile user) async {
    final db = await database;
    final map = user.toMap()..remove('id');
    final id = await db.insert('users', map);
    return user.copyWith(id: id);
  }

  Future<void> updateUser(UserProfile user) async {
    final db = await database;
    await db.update(
      'users',
      user.toMap()..remove('id'),
      where: 'id = ?',
      whereArgs: [user.id],
    );
  }

  Future<void> deleteUser(int userId) async {
    final db = await database;
    await db.delete('measurements', where: 'user_id = ?', whereArgs: [userId]);
    await db.delete(
      'balance_records',
      where: 'user_id = ?',
      whereArgs: [userId],
    );
    await db.delete('users', where: 'id = ?', whereArgs: [userId]);
  }

  // --- Measurements ---
  Future<List<MeasurementRecord>> getMeasurements({int? userId}) async {
    final db = await database;
    final rows = await db.query(
      'measurements',
      where: userId != null ? 'user_id = ?' : null,
      whereArgs: userId != null ? [userId] : null,
      orderBy: 'recorded_at DESC, id DESC',
    );
    return rows.map(MeasurementRecord.fromMap).toList();
  }

  Future<MeasurementRecord> insertMeasurement(MeasurementRecord record) async {
    final db = await database;
    final map = record.toMap()..remove('id');
    final id = await db.insert('measurements', map);
    return record.copyWith(id: id);
  }

  Future<void> updateMeasurement(MeasurementRecord record) async {
    final db = await database;
    await db.update(
      'measurements',
      record.toMap()..remove('id'),
      where: 'id = ?',
      whereArgs: [record.id],
    );
  }

  Future<void> deleteMeasurement(int id) async {
    final db = await database;
    await db.delete('measurements', where: 'id = ?', whereArgs: [id]);
  }

  Future<int> deleteSimulatedMeasurements() async {
    final db = await database;
    return db.delete('measurements', where: 'source = ?', whereArgs: ['sim']);
  }

  // --- Balance Records ---
  Future<List<BalanceRecord>> getBalanceRecords({int? userId}) async {
    final db = await database;
    final rows = await db.query(
      'balance_records',
      where: userId != null ? 'user_id = ?' : null,
      whereArgs: userId != null ? [userId] : null,
      orderBy: 'recorded_at DESC, id DESC',
    );
    return rows.map(BalanceRecord.fromMap).toList();
  }

  Future<BalanceRecord> insertBalanceRecord(BalanceRecord record) async {
    final db = await database;
    final map = record.toMap()..remove('id');
    final id = await db.insert('balance_records', map);
    return BalanceRecord(
      id: id,
      userId: record.userId,
      recordedAt: record.recordedAt,
      durationMs: record.durationMs,
      stabilityScore: record.stabilityScore,
      swayKg: record.swayKg,
      gradeLabel: record.gradeLabel,
      source: record.source,
    );
  }

  Future<void> deleteBalanceRecord(int id) async {
    final db = await database;
    await db.delete('balance_records', where: 'id = ?', whereArgs: [id]);
  }

  // --- Small Objects ---
  Future<List<SmallObjectRecord>> getSmallObjects() async {
    final db = await database;
    final rows = await db.query(
      'small_objects',
      orderBy: 'recorded_at DESC, id DESC',
      limit: 100,
    );
    return rows.map(SmallObjectRecord.fromMap).toList();
  }

  Future<SmallObjectRecord> insertSmallObject(SmallObjectRecord record) async {
    final db = await database;
    final map = record.toMap()..remove('id');
    final id = await db.insert('small_objects', map);
    return SmallObjectRecord(
      id: id,
      recordedAt: record.recordedAt,
      label: record.label,
      netWeightKg: record.netWeightKg,
      tareWeightKg: record.tareWeightKg,
    );
  }

  Future<void> deleteSmallObject(int id) async {
    final db = await database;
    await db.delete('small_objects', where: 'id = ?', whereArgs: [id]);
  }

  Future<void> clearSmallObjects() async {
    final db = await database;
    await db.delete('small_objects');
  }

  // --- Export ---
  Future<String> exportUserCsv(UserProfile user) async {
    final records = await getMeasurements(userId: user.id);
    final buf = StringBuffer();
    buf.writeln(
      '时间,成员,体重(kg),体重(斤),BMI,体脂率(%),肌肉量(kg),水分率(%),内脏脂肪,骨量(kg),蛋白质(%),基础代谢(kcal),阻抗(Ω),合并次数,来源',
    );
    for (final r in records) {
      final m = OpenScaleBodyMetricsCalculator.compute(
        weightKg: r.weightKg,
        profile: user,
        impedance: r.impedance,
      );
      buf.writeln([
        r.recordedAt.toIso8601String(),
        user.name,
        m.weightKg.toStringAsFixed(2),
        m.weightJin.toStringAsFixed(1),
        m.bmi.toStringAsFixed(1),
        m.fatPercentage?.toStringAsFixed(1) ?? '',
        m.muscleMassKg?.toStringAsFixed(1) ?? '',
        m.waterPercentage?.toStringAsFixed(1) ?? '',
        m.visceralFat.toStringAsFixed(1),
        m.boneMassKg?.toStringAsFixed(2) ?? '',
        m.proteinPercentage?.toStringAsFixed(1) ?? '',
        m.bmr,
        r.impedance ?? '',
        r.mergedCount,
        r.source,
      ].join(','));
    }
    return buf.toString();
  }

  Future<String> exportAllJson() async {
    final users = await getUsers();
    final measurements = await getMeasurements();
    final balances = await getBalanceRecords();
    return const JsonEncoder.withIndent('  ').convert({
      'exported_at': DateTime.now().toIso8601String(),
      'device': 'XMTZC05HM',
      'users': users.map((u) => u.toMap()).toList(),
      'measurements': measurements.map((m) => m.toMap()).toList(),
      'balance_records': balances.map((b) => b.toMap()).toList(),
    });
  }
}
