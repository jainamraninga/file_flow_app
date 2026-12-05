import 'dart:io';

import '../test/support/phase6d4_2_fixture_factory.dart';

Future<void> main(List<String> args) async {
  var output = 'test/fixtures/phase6d4_2/generated';
  var includeOversized = false;
  for (var i = 0; i < args.length; i++) {
    switch (args[i]) {
      case '--output':
        if (i + 1 >= args.length) {
          stderr.writeln('--output requires a directory path.');
          exitCode = 64;
          return;
        }
        output = args[++i];
      case '--include-oversized':
        includeOversized = true;
      default:
        stderr.writeln('Unknown option: ${args[i]}');
        exitCode = 64;
        return;
    }
  }

  final root = Directory(output);
  final corpus = await Phase6D42FixtureCorpus.create(
    root,
    includeOversizedImage: includeOversized,
  );
  stdout.writeln(
      'Generated ${corpus.files.length} fixtures in ${root.absolute.path}');
  stdout
      .writeln('Manifest: ${File('${root.path}/manifest.json').absolute.path}');
  stdout.writeln(
      'The manifest records each fixture’s exact byte length and SHA-256.');
}
