import 'package:plugin_platform_interface/plugin_platform_interface.dart';

import 'qpdf_flutter_poc_pigeon.dart';

abstract class QpdfFlutterPocPlatform extends PlatformInterface {
  /// Constructs a QpdfFlutterPocPlatform.
  QpdfFlutterPocPlatform() : super(token: _token);

  static final Object _token = Object();

  static QpdfFlutterPocPlatform _instance = PigeonQpdfFlutterPoc();

  /// The instance of [QpdfFlutterPocPlatform] to use.
  ///
  /// Defaults to [PigeonQpdfFlutterPoc].
  static QpdfFlutterPocPlatform get instance => _instance;

  /// Platform-specific implementations should set this with their own
  /// platform-specific class that extends [QpdfFlutterPocPlatform] when
  /// they register themselves.
  static set instance(QpdfFlutterPocPlatform instance) {
    PlatformInterface.verifyToken(instance, _token);
    _instance = instance;
  }

  Future<String?> getPlatformVersion() {
    throw UnimplementedError('platformVersion() has not been implemented.');
  }
}
