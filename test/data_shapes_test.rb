# frozen_string_literal: true

require "test_helper"
require "date"
require "hegel"
require "rbs"
require "rbs/test"
require "sigfactory/data_shapes"

class DataShapesTest < Minitest::Test
  include Hegel::Syntax::Methods

  DataShapes = Sigfactory::DataShapes
  Shape = DataShapes::Shape
  FOLDER = File.expand_path("../lib/sigfactory/data_shapes", __dir__)

  SHIPPING = {
    "type" => "object",
    "required" => %w[carrier zones],
    "additionalProperties" => false,
    "properties" => {
      "carrier" => { "enum" => %w[post courier] },
      "free_over" => { "type" => "integer" },
      "zones" => { "type" => "array", "items" => { "$ref" => "#/$defs/zone" } }
    },
    "$defs" => {
      "zone" => {
        "type" => "object", "required" => ["name"], "additionalProperties" => false,
        "properties" => { "name" => { "type" => "string" }, "days" => { "type" => %w[integer null] } }
      }
    }
  }.freeze

  def judge(text, schema, **)
    DataShapes.judge(text, DataShapes::JsonSchema.new(schema, **).shape, **)
  end

  def refused(text, schema = {}, **)
    judged = judge(text, schema, **)
    assert_nil judged.type
    judged.reasons
  end

  def test_a_file_that_holds_gets_the_type_of_the_schema
    judged = judge(<<~YAML, SHIPPING)
      carrier: post
      zones:
        - { name: north, days: 3 }
        - { name: south }
    YAML
    assert_empty judged.reasons
    assert_equal '{ "carrier" => ::String, "zones" => ::Array[{ "name" => ::String, ?"days" => (::Integer | nil) }], ?"free_over" => ::Integer }', judged.type
  end

  def test_a_file_that_misses_gets_no_type_and_no_value_is_printed
    assert_equal [
      "$.carrier is none of the values that the schema lists",
      "$.zones[0] has no name",
      "$.zones[0] has the key token, which the schema does not name"
    ], refused("carrier: pigeon\nzones: [{ token: s3cret }]\n", SHIPPING)
  end

  # YAML reads an unquoted date as a Date and an unquoted no as false.
  def test_a_scalar_is_what_yaml_makes_of_it
    text = { "type" => "string" }
    assert_equal ["$ is Date and not string"], refused("2026-12-24", text)
    assert_equal ["$ is FalseClass and not string"], refused("no", text)
    assert_equal "::String", judge('"no"', text).type
    assert_equal "(::Integer | ::Float)", judge("1.5", { "type" => "number" }).type
  end

  # A record speaks of every key, so the keys that the schema leaves open are
  # taken from the file, with no type.
  def test_an_open_schema_is_closed_by_the_keys_of_the_file
    schema = { "type" => "object", "required" => ["host"], "properties" => { "host" => { "type" => "string" } } }
    assert_equal '{ "host" => ::String, ?"port" => untyped }', judge("host: a\nport: 1\n", schema).type
    assert_equal '{ :host => ::String, ?:port => untyped }', judge("host: a\nport: 1\n", schema, symbolize_names: true).type
    assert_equal "::Hash[untyped, untyped]", judge("host: a\n1.5: b\n", schema).type
  end

  def test_keys_that_are_data
    schema = { "type" => "object", "additionalProperties" => { "type" => "integer" } }
    assert_equal "::Hash[::String, ::Integer]", judge("a: 1\nb: 2\n", schema).type
    assert_equal ["$ has a key that is Integer and not String"], refused("1: 1\n", schema)
  end

  def test_text_that_two_loaders_read_differently
    assert_equal ["line 1 has the tag !ruby/object:Order"], refused("--- !ruby/object:Order { total: 1 }")
    assert_equal ["line 2 has the tag !secret"], refused("a: 1\nb: !secret x\n")
    assert_equal ["the text holds ERB, which is run before YAML reads it"], refused("port: <%= ENV['PORT'] %>")
    assert_equal ["the text holds 2 documents and not one"], refused("--- 1\n--- 2\n")
    assert_equal ["the text holds 0 documents and not one"], refused("# nothing\n")
    assert_equal ["line 1 names a value from inside it"], refused("&a [*a]")
    assert_equal ["YAML does not read the text: Psych::SyntaxError"], refused("a: [")
  end

  def test_an_anchor_is_read
    schema = { "type" => "object", "additionalProperties" => { "type" => "object", "additionalProperties" => { "type" => "integer" } } }
    assert_equal "::Hash[::String, ::Hash[::String, ::Integer]]", judge("a: &a { x: 1 }\nb: { <<: *a, y: 2 }\n", schema).type
  end

  def test_what_the_schema_reader_cannot_read_has_no_type_and_a_note
    schema = {
      "type" => "object", "additionalProperties" => false,
      "properties" => { "self" => { "$ref" => "#" }, "far" => { "$ref" => "other.json" }, "gone" => { "$ref" => "#/$defs/x" }, "pair" => { "type" => "array", "prefixItems" => [] } }
    }
    reader = DataShapes::JsonSchema.new({ "$ref" => "#/$defs/a", "$defs" => { "a" => schema.merge("properties" => schema["properties"].merge("self" => { "$ref" => "#/$defs/a" })) } })
    assert_equal '{ ?"self" => untyped, ?"far" => untyped, ?"gone" => untyped, ?"pair" => ::Array[untyped] }', reader.shape.rbs
    assert_equal [
      "$ref #/$defs/a is inside itself, which no RBS type without a name says",
      "$ref other.json names a schema outside the document",
      "$ref #/$defs/x names nothing in the document",
      "a list with a schema for each place is read as a list of anything"
    ], reader.notes
  end

  def test_all_of_joins_the_fields
    one = { "type" => "object", "required" => ["a"], "properties" => { "a" => {}, "b" => { "type" => "integer" } } }
    two = { "type" => "object", "required" => ["b"], "properties" => { "a" => { "type" => "string" } } }
    assert_equal '{ "a" => ::String, "b" => ::Integer }', judge("a: x\nb: 1\n", { "allOf" => [one, two] }).type
  end

  STRONG = <<~RUBY
    Schema = _ = StrongJSON.new do
      # @type self: untyped
      let :item, object(name: string, price: number, count: integer?, note: any)
      let :status, enum(literal(:open), literal("done"), literal(nil))
      let :order, object(items: array(item), status: status, tags: hash(boolean), paid: optional(boolean))
      let :loose, object(id: integer).ignore
      let :made, object(**fields)
    end
  RUBY

  def test_strong_json
    shapes = DataShapes::StrongJsonText.new(STRONG).shapes
    assert_equal %w[Schema.item Schema.status Schema.order Schema.loose Schema.made], shapes.keys
    judged = DataShapes.judge("items: [{ name: pen, price: 1.5 }]\ntags: { red: true }\n", shapes["Schema.order"], symbolize_names: true)
    assert_empty judged.reasons
    assert_equal "{ :items => ::Array[{ :name => ::String, :price => (::Integer | ::Float), ?:count => (::Integer | nil), ?:note => untyped }], " \
      ":tags => ::Hash[::Symbol, bool], ?:status => (::Symbol | ::String | nil), ?:paid => (bool | nil) }", judged.type
    assert_equal "{ :id => ::Integer, ?:more => untyped }", DataShapes.judge("id: 1\nmore: 2\n", shapes["Schema.loose"], symbolize_names: true).type
    assert_equal ["$ has the key more, which the schema does not name"],
      DataShapes.judge("name: a\nprice: 1\nmore: 2\n", shapes["Schema.item"], symbolize_names: true).reasons
    assert_equal "untyped", shapes["Schema.made"].rbs
  end

  def test_the_schema_that_a_file_names
    assert_equal "../schemas/shipping.json", DataShapes.schema_named("# yaml-language-server: $schema=../schemas/shipping.json\ncarrier: post\n")
    assert_nil DataShapes.schema_named("schema: x\n")
  end

  # The library can leave sigfactory only as long as it uses nothing of it.
  def test_it_stands_alone
    texts = Dir[File.join(FOLDER, "*.rb"), "#{FOLDER}.rb"].to_h { [_1, File.read(_1)] }
    required = texts.values.flat_map { _1.scan(/^require_relative "(.+)"/).flatten }.uniq
    assert_empty required.reject { _1.start_with?("data_shapes/") || File.exist?(File.join(FOLDER, "#{_1}.rb")) }
    # Bundler loads VERSION by itself where it reads the gemspec.
    script = <<~'RUBY'
      require ARGV.fetch(0)
      shape = Sigfactory::DataShapes::JsonSchema.new({ "type" => "integer" }).shape
      puts Sigfactory::DataShapes.judge("1", shape).type, (Sigfactory.constants - [:VERSION]).inspect
    RUBY
    out, status = Open3.capture2e(Shop::UNBUNDLED, RbConfig.ruby, "-e", script, "#{FOLDER}.rb")
    assert status.success?, out
    assert_equal "::Integer\n[:DataShapes]\n", out
  end

  SCALARS = [nil, true, false, 0, 7, 1.5, "x", "no", "", :sym, Date.new(2026, 12, 24)].freeze
  KEYS = ["a", "b", "a b", "q\"", "\#{x}", "é", :a, 1, true, nil].freeze

  def data(tc, depth = 2)
    case depth.zero? ? :scalar : tc.draw(sampled_from(%i[scalar list hash]))
    when :list then Array.new(tc.draw(integers(min_value: 0, max_value: 3))) { data(tc, depth - 1) }
    when :hash then Array.new(tc.draw(integers(min_value: 0, max_value: 3))) { [tc.draw(sampled_from(KEYS)), data(tc, depth - 1)] }.to_h
    else tc.draw(sampled_from(SCALARS))
    end
  end

  # A shape near the value, so that many of them hold it.
  def shape_near(tc, value)
    case tc.draw(sampled_from(%i[near near near near any union]))
    when :any then return Shape::Any.new
    when :union then return Shape::OneOf.new(shapes: [shape_near(tc, value), shape_near(tc, tc.draw(sampled_from(SCALARS)))])
    end
    case value
    when Array then Shape::ListOf.new(item: value.empty? ? Shape::Plain.new(name: :string) : shape_near(tc, tc.draw(sampled_from(value))))
    when Hash
      return Shape::MapOf.new(key: value.keys.first.class, item: shape_near(tc, value.values.first)) if value.any? && value.keys.first && tc.draw(booleans)

      named = value.select { tc.draw(booleans) }
      required, optional = named.partition { tc.draw(booleans) }.map { |rows| rows.to_h { |key, one| [key, shape_near(tc, one)] } }
      Shape::Fields.new(required:, optional: optional.merge(tc.draw(booleans) ? { "extra" => Shape::Plain.new(name: :date) } : {}), open: tc.draw(booleans))
    else
      return Shape::Constant.new(value:) if tc.draw(booleans)

      Shape::Plain.new(name: Shape::Plain::CLASSES.find { |_, classes| classes.include?(value.class) }.first)
    end
  end

  # RBS's own run-time checker is the judge. It passes over a key that a
  # record does not name, so record? asks that apart.
  def checker
    @checker ||= begin
      env = RBS::Environment.from_loader(RBS::EnvironmentLoader.new.tap { _1.add(library: "date", version: nil) }).resolve_type_names
      RBS::Test::TypeCheck.new(self_class: Object, builder: RBS::DefinitionBuilder.new(env:), sample_size: nil, unchecked_classes: [])
    end
  end

  def named?(value, type)
    case type
    when RBS::Types::Record
      value.is_a?(Hash) && (value.keys - type.all_fields.keys).empty? && type.all_fields.all? { |key, (one, _)| !value.key?(key) || named?(value[key], one) }
    when RBS::Types::Union then type.types.any? { checker.value(value, _1) && named?(value, _1) }
    when RBS::Types::ClassInstance
      item = type.args.last
      item.nil? || (value.is_a?(Hash) ? value.values : Array(value)).all? { named?(_1, item) }
    else true
    end
  end

  def test_every_type_holds_the_data_it_was_judged_for
    typed = 0
    Hegel.test(test_cases: 400) do |tc|
      value = data(tc)
      judged = DataShapes.judge(YAML.dump(value), shape_near(tc, value))
      next unless judged.type

      typed += 1
      type = RBS::Parser.parse_type(judged.type, require_eof: true)
      assert checker.value(value, type) && named?(value, type), "#{judged.type} does not hold #{value.inspect}"
    end
    assert_operator typed, :>, 100
  end
end
