import 'dart:io';

import 'package:test/test.dart';
import 'package:tika/tika.dart';

void main() {
  group('TikaClient', () {
    late Directory tempDirectory;
    late TikaClient client;

    setUp(() async {
      tempDirectory = await Directory.systemTemp.createTemp('tika_test_');
      client = TikaClient(
        executable: Platform.resolvedExecutable,
        processArguments: <String>[_TestSupport.fakeScriptPath],
      );
    });

    tearDown(() async {
      if (tempDirectory.existsSync()) {
        await tempDirectory.delete(recursive: true);
      }
    });

    test('readText returns extracted document text', () async {
      File document = await _TestSupport.createDocument(
        directory: tempDirectory,
        name: 'sample.txt',
        contents: 'first line\nsecond line\n',
      );
      String text = await client.readText(documentPath: document.path);

      expect(text, 'first line\nsecond line\n');
    });

    test('isSupported returns a boolean result', () async {
      bool supported = await TikaClient.isSupported();

      expect(supported, isA<bool>());
    });

    test('streamLines yields plain text lines', () async {
      File document = await _TestSupport.createDocument(
        directory: tempDirectory,
        name: 'lines.txt',
        contents: 'alpha\nbeta\ngamma\n',
      );
      List<String> lines = await client
          .streamLines(documentPath: document.path)
          .toList();

      expect(lines, <String>['alpha', 'beta', 'gamma']);
    });

    test('streamToFile writes extracted text and creates parents', () async {
      File document = await _TestSupport.createDocument(
        directory: tempDirectory,
        name: 'nested_source.txt',
        contents: 'large payload line 1\nlarge payload line 2\n',
      );
      File output = File('${tempDirectory.path}/deep/output/extracted.txt');

      await client.streamToFile(documentPath: document.path, file: output);

      expect(output.existsSync(), isTrue);
      expect(
        await output.readAsString(),
        'large payload line 1\nlarge payload line 2\n',
      );
    });

    test('readText supports empty documents', () async {
      File document = await _TestSupport.createDocument(
        directory: tempDirectory,
        name: 'empty.txt',
        contents: '',
      );
      String text = await client.readText(documentPath: document.path);

      expect(text, isEmpty);
    });

    test('readText throws a TikaException on process failure', () async {
      File document = await _TestSupport.createDocument(
        directory: tempDirectory,
        name: 'failure.txt',
        contents: 'failure payload',
      );

      await expectLater(
        client.readText(
          documentPath: document.path,
          tikaArguments: const <String>['--fail'],
        ),
        throwsA(
          isA<TikaException>()
              .having((error) => error.exitCode, 'exitCode', 64)
              .having(
                (error) => error.stderr,
                'stderr',
                contains('simulated tika failure'),
              ),
        ),
      );
    });

    test('jar mode prepends java -jar arguments', () async {
      File document = await _TestSupport.createDocument(
        directory: tempDirectory,
        name: 'jar.txt',
        contents: 'jar mode works',
      );
      TikaClient jarClient = TikaClient.jar(
        jarPath: '/opt/tika-app.jar',
        javaExecutable: Platform.resolvedExecutable,
        javaArguments: <String>[_TestSupport.fakeScriptPath],
        environment: const <String, String>{
          'EXPECT_JAR': '1',
          'EXPECTED_JAR_PATH': '/opt/tika-app.jar',
        },
      );
      String text = await jarClient.readText(documentPath: document.path);

      expect(text, 'jar mode works');
    });
  });
}

class _TestSupport {
  static const String fakeScriptPath = 'test/support/fake_tika.dart';

  const _TestSupport._();

  static Future<File> createDocument({
    required Directory directory,
    required String name,
    required String contents,
  }) async {
    File document = File('${directory.path}/$name');
    await document.writeAsString(contents);
    return document;
  }
}
