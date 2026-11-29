import 'package:flutter/foundation.dart';

import 'qpdf_flutter_poc_platform_interface.dart';
import 'src/messages.g.dart';

/// An implementation of [QpdfFlutterPocPlatform] that uses Pigeon, for
/// non-web platforms.
class PigeonQpdfFlutterPoc extends QpdfFlutterPocPlatform {
  /// Creates a new plugin implementation instance.
  PigeonQpdfFlutterPoc({@visibleForTesting QpdfFlutterPocPluginApi? api})
    : _hostApi = api ?? QpdfFlutterPocPluginApi();

  final QpdfFlutterPocPluginApi _hostApi;

  @override
  Future<String?> getPlatformVersion() async {
    return _hostApi.getPlatformVersion();
  }
}
