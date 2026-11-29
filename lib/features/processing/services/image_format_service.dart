import 'dart:async';
import 'dart:io';
import 'dart:isolate';
import 'dart:math';
import 'dart:typed_data';
import 'package:image/image.dart' as img;
import 'package:path/path.dart' as p;
import '../models/image_format_config.dart';
import '../models/processing_models.dart';
import 'output_file_service.dart';

class ImageFormatService {
  ImageFormatService({OutputFileService? outputFiles})
      : _outputFiles = outputFiles ?? OutputFileService();
  final OutputFileService _outputFiles;

  Future<ProcessingResult> convert(
      {required List<DocumentInput> inputs,
      required ImageFormatConfig config,
      CancellationToken? cancellation,
      ProcessingProgressCallback? onProgress}) async {
    if (inputs.isEmpty) {
      throw const ProcessingFailure('Choose at least one image.');
    }
    final token = cancellation ?? CancellationToken();
    token.throwIfCancelled();
    final output = await _outputFiles.createOutputDirectory(config.outputName);
    final expectedExtension =
        config.format == ImageTargetFormat.jpg ? 'png' : 'jpg';
    final invalidInput = inputs.firstWhere((input) {
      final extension =
          p.extension(input.path).replaceFirst('.', '').toLowerCase();
      return config.format == ImageTargetFormat.jpg
          ? extension != 'png'
          : (extension != 'jpg' && extension != 'jpeg');
    }, orElse: () => const DocumentInput(path: '', name: '', size: 0));
    if (invalidInput.path.isNotEmpty) {
      await output.delete(recursive: true);
      throw ProcessingFailure(
          'This conversion expects $expectedExtension source images.');
    }
    final port = ReceivePort();
    final done = Completer<int>();
    Isolate? isolate;
    var finished = false;
    port.listen((message) {
      if (message is List && message.isNotEmpty) {
        if (message.first == 'progress') {
          onProgress?.call(ProcessingProgress(
              message[1] as int, message[2] as int, message[3] as String));
        }
        if (message.first == 'result') {
          finished = true;
          done.complete(message[1] as int);
        }
        if (message.first == 'error') {
          finished = true;
          done.completeError(ProcessingFailure(message[1] as String));
        }
      }
    });
    token.onCancel(() {
      if (!finished) {
        isolate?.kill(priority: Isolate.immediate);
        if (!done.isCompleted) {
          done.completeError(const ProcessingFailure('Processing cancelled.'));
        }
      }
    });
    final started = DateTime.now();
    try {
      isolate = await Isolate.spawn(_imageFormatWorker, [
        port.sendPort,
        inputs.map((input) => input.path).toList(),
        output.path,
        config.format.name,
        config.jpegQuality,
        config.maxDimension,
        config.background.name
      ]);
      if (token.isCancelled) isolate.kill(priority: Isolate.immediate);
      final totalBytes = await done.future;
      final files = output.listSync().whereType<File>().toList();
      if (files.length != inputs.length ||
          files.any((file) => file.lengthSync() < 8)) {
        throw const ProcessingFailure(
            'One or more converted images failed validation.');
      }
      return ProcessingResult(
          operationId:
              '${DateTime.now().microsecondsSinceEpoch}-${Random.secure().nextInt(1 << 32)}',
          toolName: config.format == ImageTargetFormat.jpg
              ? 'PNG to JPG'
              : 'JPG to PNG',
          inputNames: inputs.map((input) => input.name).toList(),
          outputPath: output.path,
          outputName: p.basename(output.path),
          inputBytes: inputs.fold(0, (sum, input) => sum + input.size),
          outputBytes: totalBytes,
          duration: DateTime.now().difference(started),
          pageCount: files.length,
          createdAt: DateTime.now());
    } catch (error) {
      if (await output.exists()) await output.delete(recursive: true);
      if (error is ProcessingFailure) rethrow;
      throw ProcessingFailure(
          'Could not convert these images. Confirm the files are readable and storage is available.',
          error);
    } finally {
      finished = true;
      isolate?.kill(priority: Isolate.immediate);
      port.close();
    }
  }
}

void _imageFormatWorker(List<dynamic> args) async {
  final send = args[0] as SendPort;
  final paths = (args[1] as List).cast<String>();
  try {
    var totalBytes = 0;
    for (var index = 0; index < paths.length; index++) {
      final path = paths[index];
      if (!await File(path).exists()) {
        throw 'Image is missing: ${p.basename(path)}';
      }
      final decoded = img.decodeImage(await File(path).readAsBytes());
      if (decoded == null) throw 'Image cannot be decoded: ${p.basename(path)}';
      var image = img.bakeOrientation(decoded);
      final maxDimension = args[5] as int;
      if (maxDimension > 0 && max(image.width, image.height) > maxDimension) {
        final ratio = maxDimension / max(image.width, image.height);
        image = img.copyResize(image,
            width: (image.width * ratio).round(),
            height: (image.height * ratio).round(),
            interpolation: img.Interpolation.average);
      }
      final format = args[3] as String;
      final Uint8List bytes;
      final extension = format == 'jpg' ? 'jpg' : 'png';
      if (format == 'jpg') {
        final rgb = switch (args[6] as String) {
          'black' => img.ColorRgb8(0, 0, 0),
          'lightGray' => img.ColorRgb8(240, 240, 240),
          _ => img.ColorRgb8(255, 255, 255)
        };
        final background = img.Image(width: image.width, height: image.height);
        img.fill(background, color: rgb);
        img.compositeImage(background, image);
        bytes =
            img.encodeJpg(background, quality: (args[4] as int).clamp(40, 100));
      } else {
        bytes = img.encodePng(image);
      }
      final base = p
          .basenameWithoutExtension(path)
          .replaceAll(RegExp(r'[^a-zA-Z0-9 _-]'), '_');
      final file = File(p.join(
          args[2] as String, '${base.isEmpty ? 'image' : base}.$extension'));
      var target = file;
      var suffix = 1;
      while (await target.exists()) {
        target = File(p.join(args[2] as String, '${base}_$suffix.$extension'));
        suffix++;
      }
      await target.writeAsBytes(bytes, flush: true);
      if (img.decodeImage(bytes) == null) {
        throw 'Output validation failed: ${p.basename(target.path)}';
      }
      totalBytes += bytes.length;
      send.send([
        'progress',
        index + 1,
        paths.length,
        'Converted ${p.basename(path)}'
      ]);
    }
    send.send(['result', totalBytes]);
  } catch (error) {
    send.send(['error', error.toString()]);
  }
}
