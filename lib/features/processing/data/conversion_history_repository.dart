import 'package:sqflite/sqflite.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import '../models/processing_models.dart';

class HistoryRecord {
  const HistoryRecord(
      {required this.id,
      required this.tool,
      required this.inputNames,
      required this.outputName,
      required this.outputPath,
      required this.inputBytes,
      required this.outputBytes,
      required this.status,
      required this.createdAt,
      required this.durationMs,
      this.pageCount});
  final String id, tool, outputName, outputPath, status;
  final List<String> inputNames;
  final int inputBytes, outputBytes, durationMs;
  final DateTime createdAt;
  final int? pageCount;
  bool get outputExists => outputPath.isNotEmpty;
  factory HistoryRecord.fromMap(Map<String, Object?> map) => HistoryRecord(
      id: map['id']! as String,
      tool: map['tool']! as String,
      inputNames: (map['inputs']! as String).split('\n'),
      outputName: map['output_name']! as String,
      outputPath: map['output_path']! as String,
      inputBytes: map['input_bytes']! as int,
      outputBytes: map['output_bytes']! as int,
      status: map['status']! as String,
      createdAt: DateTime.fromMillisecondsSinceEpoch(map['created_at']! as int),
      durationMs: map['duration_ms']! as int,
      pageCount: map['page_count'] as int?);
}

class ConversionHistoryRepository {
  ConversionHistoryRepository({DatabaseFactory? factory, String? databasePath})
      : _factory = factory,
        _databasePath = databasePath;

  final DatabaseFactory? _factory;
  final String? _databasePath;
  Database? _database;
  Future<Database> get _db async {
    if (_database case final db?) return db;
    final path = _databasePath ??
        p.join((await getApplicationDocumentsDirectory()).path,
            'fileflow_history.db');
    final db = await (_factory ?? databaseFactory).openDatabase(path,
        options: OpenDatabaseOptions(
            version: 1,
            onCreate: (db, _) => db.execute('''CREATE TABLE conversions (
        id TEXT PRIMARY KEY, tool TEXT NOT NULL, inputs TEXT NOT NULL,
        output_name TEXT NOT NULL, output_path TEXT NOT NULL, input_bytes INTEGER NOT NULL,
        output_bytes INTEGER NOT NULL, status TEXT NOT NULL, created_at INTEGER NOT NULL,
        duration_ms INTEGER NOT NULL, page_count INTEGER)''')));
    _database = db;
    return db;
  }

  Future<void> add(ProcessingResult result) async => (await _db).insert(
      'conversions',
      {
        'id': result.operationId,
        'tool': result.toolName,
        'inputs': result.inputNames.join('\n'),
        'output_name': result.outputName,
        'output_path': result.outputPath,
        'input_bytes': result.inputBytes,
        'output_bytes': result.outputBytes,
        'status': 'completed',
        'created_at': result.createdAt.millisecondsSinceEpoch,
        'duration_ms': result.duration.inMilliseconds,
        'page_count': result.pageCount,
      },
      conflictAlgorithm: ConflictAlgorithm.replace);

  Future<List<HistoryRecord>> list({String query = '', String? tool}) async {
    final clauses = <String>[];
    final args = <Object?>[];
    if (query.trim().isNotEmpty) {
      clauses.add('(tool LIKE ? OR inputs LIKE ? OR output_name LIKE ?)');
      final q = '%${query.trim()}%';
      args.addAll([q, q, q]);
    }
    if (tool != null) {
      clauses.add('tool = ?');
      args.add(tool);
    }
    final rows = await (await _db).query('conversions',
        where: clauses.isEmpty ? null : clauses.join(' AND '),
        whereArgs: args,
        orderBy: 'created_at DESC');
    return rows.map(HistoryRecord.fromMap).toList();
  }

  Future<void> remove(String id) async =>
      (await _db).delete('conversions', where: 'id = ?', whereArgs: [id]);
  Future<void> clear() async => (await _db).delete('conversions');

  Future<void> close() async {
    await _database?.close();
    _database = null;
  }
}
