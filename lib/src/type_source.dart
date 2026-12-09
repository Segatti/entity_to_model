import 'dart:convert';

import 'package:analyzer/dart/element/element.dart';
import 'package:analyzer/dart/element/nullability_suffix.dart';
import 'package:analyzer/dart/element/type.dart';
import 'package:path/path.dart' as p;

/// Renders types with separate prefixes so equal names in different libraries
/// and names declared by the generated model can coexist.
class TypeSource {
  TypeSource(this.outputPath, this.entityLibrary, this.reservedNames);

  final String outputPath;
  final LibraryElement entityLibrary;
  final Set<String> reservedNames;
  final _imports = <Uri, String>{};

  String get imports =>
      (_imports.keys.toList()
            ..sort((a, b) => a.toString().compareTo(b.toString())))
          .map((entry) {
            final uri = entry;
            final importPath = uri.scheme == 'file'
                ? _relativeImport(outputPath, uri.toFilePath())
                : dartString(uri.toString());
            return 'import $importPath as ${_imports[uri]};';
          })
          .join('\n');

  String core(String name) => '${_prefix(Uri.parse('dart:core'))}.$name';

  String typeParameters(List<TypeParameterElement> parameters) {
    return _typeArguments(
      parameters.map((parameter) {
        final bound = parameter.bound;
        return bound == null
            ? parameter.name!
            : '${parameter.name} extends ${type(bound)}';
      }),
    );
  }

  String publicTypeOrObject(DartType value) =>
      _publicType(value, () => '${core('Object')}?');

  String publicTypeOrDynamic(DartType value) =>
      _publicType(value, () => 'dynamic');

  String _publicType(DartType value, String Function() fallback) {
    final importsBefore = _imports.keys.toSet();
    try {
      return type(value);
    } on FormatException {
      _imports.removeWhere((uri, _) => !importsBefore.contains(uri));
      return fallback();
    }
  }

  String type(DartType type) {
    final alias = type.alias;
    if (alias != null && alias.element.isPublic) {
      return _named(
        alias.element,
        alias.typeArguments,
        alias.nullabilitySuffix,
      );
    }
    final base = switch (type) {
      InterfaceType() => _named(
        type.element,
        type.typeArguments,
        NullabilitySuffix.none,
      ),
      TypeParameterType() => type.element.name!,
      FunctionType() => _function(type),
      RecordType() => _record(type),
      DynamicType() || InvalidType() => 'dynamic',
      NeverType() => core('Never'),
      VoidType() => 'void',
      _ => throw FormatException('Tipo sem representação em Dart: $type.'),
    };
    return '$base${_nullable(type.nullabilitySuffix)}';
  }

  String _named(
    Element element,
    List<DartType> arguments,
    NullabilitySuffix suffix,
  ) {
    final uri = element.library!.uri;
    if (element.isPrivate || uri.toString().startsWith('dart:_')) {
      throw FormatException(
        'O tipo ${element.displayName} não pode ser importado.',
      );
    }
    return '${_prefix(_importUri(element, uri))}.${element.name}'
        '${_typeArguments(arguments.map(type))}${_nullable(suffix)}';
  }

  Uri _importUri(Element element, Uri definingUri) {
    if (!_isPackageImplementation(definingUri) ||
        definingUri.pathSegments.first ==
            entityLibrary.uri.pathSegments.firstOrNull) {
      return definingUri;
    }
    for (final fragment in entityLibrary.fragments) {
      for (final import in fragment.libraryImports) {
        final library = import.importedLibrary;
        if (library != null &&
            !_isPackageImplementation(library.uri) &&
            library.exportNamespace.get2(element.name!) == element) {
          return library.uri;
        }
      }
    }
    return definingUri;
  }

  bool _isPackageImplementation(Uri uri) =>
      uri.scheme == 'package' &&
      uri.pathSegments.length > 2 &&
      uri.pathSegments[1] == 'src';

  String _prefix(Uri uri) => _imports.putIfAbsent(uri, () {
    var index = _imports.length;
    while (reservedNames.contains('model_import_$index') ||
        _imports.containsValue('model_import_$index')) {
      index++;
    }
    return 'model_import_$index';
  });

  String _typeArguments(Iterable<String> arguments) =>
      arguments.isEmpty ? '' : '<${arguments.join(', ')}>';

  String _nullable(NullabilitySuffix suffix) =>
      suffix == NullabilitySuffix.question ? '?' : '';

  String _function(FunctionType function) {
    final required = <String>[];
    final optional = <String>[];
    final named = <String>[];
    for (final parameter in function.formalParameters) {
      final parameterType = type(parameter.type);
      if (parameter.isNamed) {
        named.add(
          '${parameter.isRequiredNamed ? 'required ' : ''}$parameterType ${parameter.name}',
        );
      } else if (parameter.isOptionalPositional) {
        optional.add(parameterType);
      } else {
        required.add(parameterType);
      }
    }
    final parameters = [
      ...required,
      if (optional.isNotEmpty) '[${optional.join(', ')}]',
      if (named.isNotEmpty) '{${named.join(', ')}}',
    ];
    return '${type(function.returnType)} Function${typeParameters(function.typeParameters)}'
        '(${parameters.join(', ')})';
  }

  String _record(RecordType record) {
    final positional = record.positionalFields.map((field) => type(field.type));
    final named = record.namedFields.map(
      (field) => '${type(field.type)} ${field.name}',
    );
    if (named.isEmpty && positional.length == 1)
      return '(${positional.single},)';
    return '(${[...positional, if (named.isNotEmpty) '{${named.join(', ')}}'].join(', ')})';
  }
}

String dartString(String value) => jsonEncode(value).replaceAll(r'$', r'\$');

String _relativeImport(String from, String to) => dartString(
  Uri(path: p.split(p.relative(to, from: p.dirname(from))).join('/'))
      .toString(),
);
