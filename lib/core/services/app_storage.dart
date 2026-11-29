import 'dart:io';
import 'package:path_provider/path_provider.dart';

/// Private app storage locations for future staged processing output.
class AppStorage {
  Future<Directory> get documents async => getApplicationDocumentsDirectory();
  Future<Directory> get temporary async => getTemporaryDirectory();
}
