import 'package:analyzer/dart/element/element.dart';

import '../model_generator.dart';
import 'type_source.dart';

class ModelMapping {
  ModelMapping(this.entity) : constructor = _selectConstructor(entity);

  final ClassElement entity;
  final ConstructorElement? constructor;
  late final _excludedProperties = {
    for (final parameter
        in constructor?.formalParameters ?? <FormalParameterElement>[])
      if (_parameterOptions(parameter).any((option) => !option.includeInToMap))
        _propertyName(parameter),
  };

  bool includeInToMap(GetterElement getter) =>
      !_excludedProperties.contains(getter.name) &&
      _fieldOptions(getter).every((option) => option.includeInToMap);

  String renderFromMap(String model, String entityType, TypeSource types) {
    final constructor = this.constructor;
    if (constructor == null) return '';

    final map = types.core('Map');
    final string = types.core('String');
    final object = types.core('Object');
    final function = types.core('Function');
    final formatException = types.core('FormatException');
    final validation = StringBuffer();
    final positional = <String>[];
    final named = <String>[];
    final parameters = <({FormalParameterElement parameter, String key})>[];
    String? previousOptionalKey;

    for (final parameter in constructor.formalParameters) {
      final propertyName = _propertyName(parameter);
      final getter = entity.thisType.lookUpGetter(propertyName, entity.library);
      final options = [
        ..._parameterOptions(parameter),
        ..._fieldOptions(getter),
      ];
      final inputKey =
          options.map((option) => option.fromMapKey).nonNulls.firstOrNull ??
          parameter.name!;
      final key = dartString(inputKey);
      parameters.add((parameter: parameter, key: key));
      final hasKey = 'map.containsKey($key)';
      final value = 'map[$key]';
      if (parameter.isRequired) {
        final message = dartString('Chave obrigatória ausente: $inputKey');
        validation.writeln(
          'if (!$hasKey) { throw $formatException($message); }',
        );
      }
      if (parameter.isOptionalPositional) {
        if (previousOptionalKey != null) {
          final previousKey = dartString(previousOptionalKey);
          final message = dartString(
            'Parâmetro posicional anterior ausente: $previousOptionalKey',
          );
          validation.writeln(
            'if ($hasKey && !map.containsKey($previousKey)) { '
            'throw $formatException($message); }',
          );
        }
        previousOptionalKey = inputKey;
      }

      final argument = parameter.isNamed ? '#${parameter.name}: $value' : value;
      final entry = parameter.isOptional ? 'if ($hasKey) $argument' : argument;
      (parameter.isNamed ? named : positional).add(entry);
    }

    final constructorName = constructor.name!;
    final namedArgument = named.isEmpty ? '' : ', {${named.join(', ')}}';
    // Omitir argumentos ausentes mantém os defaults no construtor da entidade.
    final invocation = entity.typeParameters.isEmpty
        ? 'return $model.fromEntity('
              '$function.apply($entityType.$constructorName, '
              '[${positional.join(', ')}]$namedArgument) as $entityType);'
        : _staticInvocation(
            model,
            entityType,
            constructorName,
            parameters,
            types,
          );
    return '''
factory $model.fromMap($map<$string, $object?> map) {
  $validation
  $invocation
}
''';
  }
}

// Dart2js does not forward named arguments with Function.apply on an
// instantiated generic constructor tear-off.
String _staticInvocation(
  String model,
  String entityType,
  String constructorName,
  List<({FormalParameterElement parameter, String key})> parameters,
  TypeSource types,
) {
  String invoke(List<String> arguments) =>
      'return $model.fromEntity($entityType.$constructorName(${arguments.join(', ')}));';

  String build(int index, List<String> arguments) {
    if (index == parameters.length) return invoke(arguments);
    final (parameter: parameter, key: key) = parameters[index];
    final type = types.publicTypeOrDynamic(parameter.type);
    final accessor = 'map[$key]';
    final value = type == types.core('Object') + '?'
        ? accessor
        : '($accessor as $type)';
    final label = parameter.isNamed ? '${parameter.name}: ' : '';
    if (parameter.isRequired) {
      return build(index + 1, [...arguments, '$label$value']);
    }
    final defaultValue = _scalarDefault(parameter);
    if (defaultValue != null) {
      final entry = 'map.containsKey($key) ? $value : $defaultValue';
      return build(index + 1, [...arguments, '$label$entry']);
    }
    // Keep the original default for constants whose source may be private.
    final present = build(index + 1, [...arguments, '$label$value']);
    final absent = parameter.isNamed
        ? build(index + 1, arguments)
        : invoke(arguments);
    return 'if (map.containsKey($key)) { $present } else { $absent }';
  }

  return build(0, []);
}

String? _scalarDefault(FormalParameterElement parameter) {
  final value = parameter.computeConstantValue();
  if (value == null) {
    return parameter.hasDefaultValue ? null : 'null';
  }
  if (value.isNull) return 'null';
  final string = value.toStringValue();
  if (string != null) return dartString(string);
  final decimal = value.toDoubleValue();
  return value.toBoolValue()?.toString() ??
      value.toIntValue()?.toString() ??
      (decimal != null && decimal.isFinite ? decimal.toString() : null);
}

ConstructorElement? _selectConstructor(ClassElement entity) {
  final candidates = entity.constructors.where(
    (constructor) =>
        constructor.isPublic && (!entity.isAbstract || constructor.isFactory),
  );
  final unnamed = entity.unnamedConstructor;
  if (unnamed != null && candidates.contains(unnamed)) return unnamed;
  return candidates.length == 1 ? candidates.single : null;
}

String _propertyName(FormalParameterElement parameter) {
  for (final linked in [parameter, ..._linkedParameters(parameter)]) {
    if (linked is FieldFormalParameterElement && linked.field?.name != null) {
      return linked.field!.name!;
    }
  }
  return parameter.name!;
}

Iterable<FormalParameterElement> _linkedParameters(
  FormalParameterElement parameter,
) sync* {
  while (parameter is SuperFormalParameterElement) {
    final linked = parameter.superConstructorParameter;
    if (linked == null) return;
    yield linked;
    parameter = linked;
  }
}

Iterable<ModelField> _parameterOptions(FormalParameterElement parameter) sync* {
  yield _options(parameter);
  yield* _linkedParameters(parameter).map(_options);
}

Iterable<ModelField> _fieldOptions(GetterElement? getter) sync* {
  if (getter == null) return;
  yield _options(getter);
  yield _options(getter.variable);
}

ModelField _options(Element element) {
  for (final annotation in element.metadata.annotations) {
    final constructor = annotation.element;
    if (constructor is! ConstructorElement ||
        constructor.enclosingElement.name != 'ModelField' ||
        constructor.library.uri.toString() !=
            'package:model_generator/model_generator.dart') {
      continue;
    }
    final value = annotation.computeConstantValue();
    return ModelField(
      includeInToMap: value?.getField('includeInToMap')?.toBoolValue() ?? true,
      fromMapKey: value?.getField('fromMapKey')?.toStringValue(),
    );
  }
  return const ModelField();
}
