// Thin CLI of the BWRE/1 Dart port.
import 'dart:io';

import 'package:bwre/bwre.dart';

void main(List<String> argv) {
  String? scenePath;
  String? eventsPath;
  var lang = 'dart';
  for (var i = 0; i < argv.length; i++) {
    switch (argv[i]) {
      case '--scene':
        if (i + 1 < argv.length) scenePath = argv[++i];
        break;
      case '--events':
        if (i + 1 < argv.length) eventsPath = argv[++i];
        break;
      case '--lang':
        if (i + 1 < argv.length) lang = argv[++i];
        break;
    }
  }
  if (scenePath == null) {
    stderr.writeln('usage: bwre --scene <path.scene> [--events <path.events>] [--lang <id>]');
    exitCode = 2;
    return;
  }
  final sceneText = File(scenePath).readAsStringSync();
  final sc = parseScene(sceneText);
  final events = eventsPath == null ? <Ev>[] : parseEvents(File(eventsPath).readAsStringSync());
  stdout.write(canonical(sc, events, lang));
}
