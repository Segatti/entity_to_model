/// Marca uma classe de domínio para geração de um model.
const useModel = _UseModel();

class _UseModel {
  const _UseModel();
}

/// Configura como uma propriedade é lida e escrita pelo model gerado.
class ModelField {
  const ModelField({this.includeInToMap = true, this.fromMapKey});

  /// Controla se a propriedade aparece no mapa retornado por `toMap()`.
  final bool includeInToMap;

  /// Indica a chave de entrada de `fromMap()`.
  final String? fromMapKey;
}
