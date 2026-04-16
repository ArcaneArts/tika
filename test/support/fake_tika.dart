import 'dart:io';

void main(List<String> arguments) async {
  bool shouldFail = arguments.contains('--fail');
  bool expectJar = Platform.environment['EXPECT_JAR'] == '1';
  String expectedJarPath = Platform.environment['EXPECTED_JAR_PATH'] ?? '';
  int jarIndex = arguments.indexOf('-jar');

  if (expectJar && jarIndex == -1) {
    stderr.writeln('expected -jar to be passed to the process');
    exitCode = 9;
    return;
  }

  if (expectJar && expectedJarPath.isNotEmpty) {
    if (jarIndex == -1 || jarIndex + 1 >= arguments.length) {
      stderr.writeln('expected a jar path after -jar');
      exitCode = 10;
      return;
    }

    if (arguments[jarIndex + 1] != expectedJarPath) {
      stderr.writeln('unexpected jar path: ${arguments[jarIndex + 1]}');
      exitCode = 11;
      return;
    }
  }

  if (shouldFail) {
    stderr.writeln('simulated tika failure');
    exitCode = 64;
    return;
  }

  int textIndex = arguments.indexOf('--text');

  if (textIndex == -1 || textIndex + 1 >= arguments.length) {
    stderr.writeln('missing --text input path');
    exitCode = 65;
    return;
  }

  String documentPath = arguments[textIndex + 1];
  String contents = await File(documentPath).readAsString();
  stdout.write(contents);
}
