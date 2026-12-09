import 'dart:io';

import 'package:args/args.dart';
import 'package:model_generator/src/config.dart';
import 'package:model_generator/src/generator.dart';
import 'package:path/path.dart' as p;

Future<void> main(List<String> arguments) async {
  final parser = ArgParser()
    ..addOption(
      'root',
      defaultsTo: '.',
      help: 'Raiz do pacote Dart ou Flutter.',
    )
    ..addOption('config', help: 'Arquivo YAML relativo à raiz do pacote.')
    ..addFlag('help', abbr: 'h', negatable: false, help: 'Exibe esta ajuda.');

  try {
    final options = parser.parse(arguments);
    if (options.flag('help')) {
      stdout.writeln('Uso: dart run model_generator [opções]');
      stdout.writeln(parser.usage);
      return;
    }

    if (options.rest.isNotEmpty) {
      throw FormatException(
        'Argumentos inesperados: ${options.rest.join(' ')}.',
      );
    }

    final root = p.normalize(p.absolute(options.option('root')!));
    final config = ModelConfig.load(root, options.option('config'));
    final result = await generateModels(root, config);
    stdout.writeln(
      '${result.models} model(s) encontrado(s), ${result.updated} arquivo(s) atualizado(s).',
    );
  } on FormatException catch (error) {
    stderr.writeln(error);
    exitCode = 1;
  } on FileSystemException catch (error) {
    stderr.writeln(error);
    exitCode = 1;
  }
}
