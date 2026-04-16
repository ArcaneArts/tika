import 'dart:async';
import 'dart:convert';
import 'dart:io';

class TikaClient {
  final String executable;
  final List<String> processArguments;
  final String? workingDirectory;
  final Map<String, String> environment;
  final bool includeParentEnvironment;
  final bool runInShell;

  static Future<bool> isSupported() async {
    try {
      ProcessResult result = await Process.run('tika', const <String>[
        '--version',
      ]);
      return result.exitCode == 0;
    } on ProcessException catch (_) {
      return false;
    }
  }

  TikaClient({
    this.executable = 'tika',
    List<String> processArguments = const <String>[],
    this.workingDirectory,
    Map<String, String> environment = const <String, String>{},
    this.includeParentEnvironment = true,
    this.runInShell = false,
  }) : processArguments = List<String>.unmodifiable(processArguments),
       environment = Map<String, String>.unmodifiable(environment);

  factory TikaClient.jar({
    required String jarPath,
    String javaExecutable = 'java',
    List<String> javaArguments = const <String>[],
    String? workingDirectory,
    Map<String, String> environment = const <String, String>{},
    bool includeParentEnvironment = true,
    bool runInShell = false,
  }) => TikaClient(
    executable: javaExecutable,
    processArguments: <String>[...javaArguments, '-jar', jarPath],
    workingDirectory: workingDirectory,
    environment: environment,
    includeParentEnvironment: includeParentEnvironment,
    runInShell: runInShell,
  );

  Future<String> readText({
    required String documentPath,
    Encoding encoding = utf8,
    List<String> tikaArguments = const <String>[],
  }) async {
    StringBuffer buffer = StringBuffer();

    await for (String chunk in streamText(
      documentPath: documentPath,
      encoding: encoding,
      tikaArguments: tikaArguments,
    )) {
      buffer.write(chunk);
    }

    return buffer.toString();
  }

  Stream<String> streamLines({
    required String documentPath,
    Encoding encoding = utf8,
    List<String> tikaArguments = const <String>[],
  }) => streamText(
    documentPath: documentPath,
    encoding: encoding,
    tikaArguments: tikaArguments,
  ).transform(const LineSplitter());

  Future<void> streamToFile({
    required String documentPath,
    required File file,
    Encoding encoding = utf8,
    List<String> tikaArguments = const <String>[],
  }) async {
    await file.parent.create(recursive: true);

    IOSink sink = file.openWrite(encoding: encoding);

    try {
      await for (String chunk in streamText(
        documentPath: documentPath,
        encoding: encoding,
        tikaArguments: tikaArguments,
      )) {
        sink.write(chunk);
      }

      await sink.flush();
    } finally {
      await sink.close();
    }
  }

  Stream<String> streamText({
    required String documentPath,
    Encoding encoding = utf8,
    List<String> tikaArguments = const <String>[],
  }) async* {
    List<String> arguments = _buildTextArguments(
      documentPath: documentPath,
      tikaArguments: tikaArguments,
    );
    Process process = await _startProcess(arguments: arguments);
    Stream<String> stdoutStream = process.stdout.transform(encoding.decoder);
    Future<String> stderrFuture = process.stderr
        .transform(encoding.decoder)
        .join();
    bool finished = false;

    try {
      await for (String chunk in stdoutStream) {
        yield chunk;
      }

      int exitCode = await process.exitCode;
      String stderrOutput = await stderrFuture;
      finished = true;

      if (exitCode != 0) {
        throw TikaException(
          message: 'Apache Tika exited with a non-zero status.',
          command: executable,
          arguments: arguments,
          exitCode: exitCode,
          stderr: stderrOutput,
        );
      }
    } finally {
      if (!finished) {
        process.kill();

        try {
          await stderrFuture;
        } catch (_) {}

        try {
          await process.exitCode;
        } catch (_) {}
      }
    }
  }

  List<String> _buildTextArguments({
    required String documentPath,
    required List<String> tikaArguments,
  }) => <String>[...processArguments, ...tikaArguments, '--text', documentPath];

  Future<Process> _startProcess({required List<String> arguments}) async {
    try {
      return await Process.start(
        executable,
        arguments,
        workingDirectory: workingDirectory,
        environment: environment,
        includeParentEnvironment: includeParentEnvironment,
        runInShell: runInShell,
      );
    } on ProcessException catch (error) {
      throw TikaException(
        message:
            'Unable to start Apache Tika. Make sure `$executable` is installed and available on PATH.',
        command: executable,
        arguments: arguments,
        cause: error,
      );
    }
  }
}

class TikaException implements Exception {
  final String message;
  final String command;
  final List<String> arguments;
  final int? exitCode;
  final String? stderr;
  final Object? cause;

  TikaException({
    required this.message,
    required this.command,
    required List<String> arguments,
    this.exitCode,
    this.stderr,
    this.cause,
  }) : arguments = List<String>.unmodifiable(arguments);

  @override
  String toString() {
    StringBuffer buffer = StringBuffer('TikaException: $message');

    buffer.write(' Command: $command');

    if (arguments.isNotEmpty) {
      buffer.write(' ${arguments.join(' ')}');
    }

    if (exitCode != null) {
      buffer.write(' Exit code: $exitCode.');
    }

    if (stderr != null && stderr!.trim().isNotEmpty) {
      buffer.write(' STDERR: ${stderr!.trim()}');
    }

    if (cause != null) {
      buffer.write(' Cause: $cause');
    }

    return buffer.toString();
  }
}
