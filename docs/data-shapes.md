# Types for the data of a YAML file

`YAML.load_file("config/shipping.yml")` gives a value that no Ruby code describes, so everything read from it is `untyped`.
Many projects already have a description of such data: a schema.
`Sigfactory::DataShapes` holds the file to the schema and, where the file fits, gives the RBS type of the loaded value.

It is a library inside sigfactory. It uses nothing else of sigfactory, so it can become a gem of its own.
No signature that sigfactory writes stands on it yet.

```ruby
schema = Sigfactory::DataShapes::JsonSchema.new(JSON.parse(File.read("schemas/shipping.json")))
Sigfactory::DataShapes.judge(File.read("config/shipping.yml"), schema.shape)
# type:    { "carrier" => ::String, "zones" => ::Array[{ "name" => ::String }], ?"free_over" => ::Integer }
# reasons: []
```

A file that does not fit has no type. The reasons name the place and the class, and never a value, since a configuration file may hold a secret:

```
$.zones[0].name is FalseClass and not string
```

(YAML reads an unquoted `no` as false.)

## What a type shows

The schema claims a type, and the data decides.
Each part of the type is held to the value that Psych gives for the text, so a schema that is wrong, or that `DataShapes` reads wrongly, costs a type and does not give a false one.
A test makes random data and shapes and asks RBS's own run-time checker whether each type holds its data.

A type is of the loaded value of the text that was read, at the time of the load. Whoever writes a signature from it must settle three things:

- **The file at run time is the file that was read.** This holds for a file of the repository. It does not hold for a file that a deployment writes, or that another task dumps.
- **The value does not change after the load**, or changes only within its type. A checker sees a write such as `config["carrier"] = 1` on the typed value, and not one on a value whose type was lost.
- **The loader and its options.** `symbolize_names: true` gives other keys, and `JsonSchema` and `judge` take the same option.

## What has no type

- A tag, such as `!ruby/object:Order` or `!secret`. The first builds an object with no `new`, and the second means what the application registered. YAML that carries Ruby objects is out of scope.
- ERB. The text that YAML reads is known only when the template runs.
- Several documents, no document, and an alias inside the value that it names.
- A file that is not there. A schema alone is a claim that nothing was held to.

The first of these is about the type of the data. It does not say that a loader such as `YAML.load_stream` builds no object of the application, and sigfactory never takes that for granted. The instance variables stay `untyped`, and `sigfactory untyped` names the load to write instead, `YAML.safe_load_stream`.

## Records and other keys

An RBS record speaks of every key of the hash, since `each` gives the union of its values.
A JSON Schema lets other keys pass unless it says `additionalProperties: false`.
So the type of an open object also names the other keys that the file holds, with the type `untyped`.

## Which schemas

| Schema | How it is read | Differs from the library |
| --- | --- | --- |
| JSON Schema | `type`, `properties`, `required`, `additionalProperties`, `items`, `enum`, `const`, `anyOf`, `oneOf`, `allOf`, and `$ref` in the same document | `integer` does not take `2.0`, which Ruby holds as a Float. A keyword that changes no type, such as `pattern`, is not checked |
| StrongJSON | The `let`s of `Schema = StrongJSON.new do ... end`, from the text, with nothing run | A string is `numeric` whatever it spells, since its type is the same |

A YAML file can name its JSON Schema in the comment that [yaml-language-server](https://github.com/redhat-developer/yaml-language-server) reads (`# yaml-language-server: $schema=../schemas/shipping.json`, relative to the file). `DataShapes.schema_named` gives it, so a project need not say it twice.

Compared on 2026-12-24 with strong_json 2.1.2 and json_schemer 2.5.0, on 12,000 random pairs of a schema and a value for each.
StrongJSON accepted no value that `DataShapes` refused. json_schemer accepted 45, each one a Float such as `2.0` for `integer`.
`DataShapes` accepted 57 and 95 that the libraries refused, as `numeric` and an `allOf` of two scalars; the types hold there too.

## What was there before

| Tool | What it does | What is missing here |
| --- | --- | --- |
| [strong_json](https://github.com/soutaro/strong_json) | Checks at run time, and ships signatures by which `coerce` returns the type | A person writes the type a second time in RBS, and the application must call `coerce` |
| [rbs_json_schema](https://github.com/ruby/rbs_json_schema) | Writes RBS from a JSON Schema | 0.1.0 of 2021 is the newest. It looks at no data, writes symbol keys, and writes each field as required |
| [rbs_config](https://github.com/tk0miya/rbs_config) | Writes RBS from the values of `config_for` and the config gem | It reads the values of one environment and no schema |
| [json_schemer](https://github.com/davishmcclurg/json_schemer), [yaml-schema](https://rubygems.org/gems/yaml-schema) | Validate at run time | They give no type |

## Where it would count

In the four [target applications](goals.md#target-applications) two lines read a YAML file, and no lock holds one of these schema libraries:

- Campfire, `app/models/purchaser.rb:17`: `config/purchased_by.yml`, which the repository does not hold.
- Lobsters, `lib/tasks/migrate.rake:26`: `dump.yml`, which another task writes.

So it gives no type there today. Data from outside is mostly JSON in these applications (`JSON.parse` of a response), which only a check at run time can type.
