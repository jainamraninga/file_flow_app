import 'package:flutter_test/flutter_test.dart';
import 'package:qpdf_flutter_poc/qpdf_flutter_poc.dart';
import 'package:qpdf_flutter_poc/qpdf_flutter_poc_pigeon.dart';
import 'package:qpdf_flutter_poc/qpdf_flutter_poc_platform_interface.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';

class MockQpdfFlutterPocPlatform
    with MockPlatformInterfaceMixin
    implements QpdfFlutterPocPlatform {
  @override
  Future<String?> getPlatformVersion() => Future.value('42');
}

void main() {
  final initialPlatform = QpdfFlutterPocPlatform.instance;

  test('PigeonQpdfFlutterPoc is the default instance', () {
    expect(initialPlatform, isInstanceOf<PigeonQpdfFlutterPoc>());
  });

  test('getPlatformVersion', () async {
    QpdfFlutterPoc qpdfFlutterPocPlugin = QpdfFlutterPoc();
    MockQpdfFlutterPocPlatform fakePlatform = MockQpdfFlutterPocPlatform();
    QpdfFlutterPocPlatform.instance = fakePlatform;

    expect(await qpdfFlutterPocPlugin.getPlatformVersion(), '42');
  });
}
