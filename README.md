# Model Generator

Gera classes `*.model.dart` para classes públicas marcadas com `@useModel`
em `lib/`. Requer Dart 3.14 ou superior.

## 1. Instale a dependência

Adicione o repositório GitHub público `Segatti/entity_to_model` em
`dependencies` no `pubspec.yaml` do app:

```yaml
dependencies:
  model_generator:
    git:
      url: https://github.com/Segatti/entity_to_model.git
      ref: main
```

Execute `flutter pub get` no app Flutter ou `dart pub get` em um pacote Dart.

## 2. Anote a entidade

Crie o arquivo `lib/features/catalog/domain/entities/product_entity.dart`.

```dart
import 'package:model_generator/model_generator.dart';

@useModel
class ProductEntity {
  const ProductEntity({
    required this.id,
    this.active = true,
    this.description,
  });

  @ModelField(fromMapKey: 'product_id')
  final String id;

  final bool active;

  @ModelField(includeInToMap: false, fromMapKey: 'product_description')
  final String? description;
}
```

Declare os campos que o model deve expor e inicialize-os com `this.campo`,
como no exemplo. Getters públicos também podem aparecer em `toMap()`.

## 3. Gere o model

Execute o comando na raiz do app ou pacote que contém a entidade.

```sh
dart run model_generator
```

Da raiz do monorepo, passe `--root apps/bew` para gerar no BEW.

```sh
dart run model_generator --root apps/bew
```

O exemplo gera a classe `ProductModel` em
`lib/features/catalog/data/models/product.model.dart`. O nome vem da
classe anotada. O sufixo `Entity` é opcional, então uma classe chamada
`Product` gera os mesmos nomes.

## 4. Use o model

Salve este exemplo em `lib/features/catalog/example.dart` para testar as conversões.

```dart
import 'data/models/product.model.dart';
import 'domain/entities/product_entity.dart';

void main() {
  final model = ProductModel.fromMap({
    'product_id': '42',
    'product_description': 'Visível no model',
  });

  print(model.id);          // 42
  print(model.active);      // true, valor padrão do construtor
  print(model.description); // Visível no model
  print(model.toMap());     // {active: true, id: 42}

  final ProductEntity entity = model.toEntity();
  final wrapped = ProductModel.fromEntity(entity);
  print(identical(wrapped.toEntity(), entity)); // true
}
```

| Método | Comportamento |
| --- | --- |
| `fromMap(map)` | Lê os parâmetros do construtor a partir do mapa. |
| `fromEntity(entity)` | Cria o model a partir de uma instância existente. |
| `toEntity()` | Retorna a instância da entidade que o model contém. |
| `toMap()` | Lê os valores atuais das propriedades públicas, inclusive as herdadas. O mapa é raso e mantém os valores originais, incluindo nulos e objetos aninhados. |

### Personalize campos com `@ModelField`

| Opção | Efeito |
| --- | --- |
| `fromMapKey: 'product_id'` | Faz `fromMap()` ler `product_id`. A chave de saída em `toMap()` continua sendo `id`. |
| `includeInToMap: false` | Omite a propriedade de `toMap()`. Ela continua disponível no model e pode ser lida por `fromMap()`. |

A anotação pode ser colocada no campo, no getter ou no parâmetro do construtor.
Como a chave de entrada pode ser diferente da de saída, o mapa produzido por
`toMap()` pode precisar de ajustes para ser lido por `fromMap()`.

`fromMap()` dá preferência ao construtor público sem nome quando ele pode
ser chamado. Também aceita um construtor nomeado quando ele é a única opção pública.
Para classes sem um construtor público inequívoco, use `fromEntity()`.

- Uma chave obrigatória ausente gera `FormatException`.
- Uma chave opcional ausente preserva o valor padrão. Um `null` explícito
  é passado ao construtor.
- Os valores do mapa devem ser compatíveis com os tipos do construtor.
  Converta objetos aninhados e outros valores antes de chamar `fromMap()`.
- Ao informar um argumento posicional opcional, inclua também as chaves
  dos argumentos posicionais opcionais anteriores.

Propriedades com tipos privados são expostas como `Object?`. Se a propriedade
tiver o mesmo nome de um método do model, seu valor fica acessível pelo mapa
quando ela estiver incluída em `toMap()`.

## Configure as pastas

Crie `model_generator.yaml` na raiz do app ou pacote para personalizar
os caminhos. Se o arquivo estiver ausente, a CLI aplica os valores abaixo.
[Arquivo de exemplo](model_generator.example.yaml)

```yaml
entity_directory: domain/entities
model_directory: data/models
```

| Propriedade | Caminho relativo ao módulo |
| --- | --- |
| `entity_directory` | Identifica a pasta das entidades dentro do módulo. |
| `model_directory` | Define a pasta de saída dentro do mesmo módulo. |

Por exemplo, com `entity_directory: core/records` e
`model_directory: infra/dtos`, a entidade em
`lib/catalog/core/records/product.dart` gera o model em
`lib/catalog/infra/dtos/product.model.dart`. Para um arquivo fora da pasta
configurada de entidades, a saída é `../<model_directory>` em relação à
pasta desse arquivo.

Para indicar outro YAML, passe a `--config` o caminho relativo ao pacote alvo.

```sh
dart run model_generator --root apps/bew --config config/models.yaml
```

## Regenere quando a entidade mudar

Execute o mesmo comando após editar a entidade. A CLI atualiza o arquivo
gerado para aquela classe e origem, e preserva arquivos escritos à mão.
Se renomear, mover ou remover a classe, remova manualmente o arquivo gerado
anterior.

Se o comando informar `0 model(s) encontrado(s)`, confira se a classe é
pública, está em `lib/` do pacote alvo e importa
`package:model_generator/model_generator.dart`. Se houver models encontrados
e `0 arquivo(s) atualizado(s)`, o conteúdo gerado já está atualizado.
