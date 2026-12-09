import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:yaml/yaml.dart';

class ModelConfig {
  const ModelConfig({
    this.entityDirectory = 'domain/entities',
    this.modelDirectory = 'data/models',
  });

  final String entityDirectory;
  final String modelDirectory;

  static ModelConfig load(String root, String? configPath) {
    final file = File(
      p.normalize(p.join(root, configPath ?? 'model_generator.yaml')),
    );
    if (configPath == null && !file.existsSync()) return const ModelConfig();

    final yaml = loadYaml(file.readAsStringSync(), sourceUrl: file.uri);
    final config = _configMap(yaml, file.path, {
      'entity_directory',
      'model_directory',
    });
    return ModelConfig(
      entityDirectory: _directory(
        config,
        'entity_directory',
        'domain/entities',
      ),
      modelDirectory: _directory(config, 'model_directory', 'data/models'),
    );
  }

  String outputDirectory(String root, String sourcePath) =>
      p.join(moduleDirectory(root, sourcePath), modelDirectory);

  String moduleDirectory(String root, String sourcePath) =>
      _findModule(root, sourcePath, entityDirectory) ??
      p.dirname(p.dirname(sourcePath));
}

Map<Object?, Object?> _configMap(Object? value, String path, Set<String> keys) {
  if (value == null) return const {};
  if (value is! YamlMap || value.keys.any((key) => !keys.contains(key))) {
    throw FormatException('$path aceita apenas: ${keys.join(', ')}.');
  }
  return value;
}

String _directory(Map<Object?, Object?> yaml, String key, String fallback) {
  if (!yaml.containsKey(key)) return fallback;
  final value = yaml[key];
  if (value is! String ||
      value.trim() != value ||
      value.contains(r'\') ||
      p.posix.isAbsolute(value) ||
      p.windows.isAbsolute(value) ||
      RegExp(r'^[a-zA-Z]:').hasMatch(value) ||
      value
          .split('/')
          .any(
            (segment) => segment.isEmpty || segment == '.' || segment == '..',
          )) {
    throw FormatException(
      '$key deve ser um caminho relativo com segmentos separados por /.',
    );
  }
  return value;
}

String? _findModule(String root, String sourcePath, String directory) {
  final prefix = directory.split('/');
  final segments = p.split(p.relative(p.dirname(sourcePath), from: root));
  for (var start = segments.length - prefix.length; start >= 1; start--) {
    final candidate = segments.sublist(start, start + prefix.length);
    if (p.joinAll(candidate) == p.joinAll(prefix)) {
      return p.joinAll([root, ...segments.take(start)]);
    }
  }
  return null;
}
