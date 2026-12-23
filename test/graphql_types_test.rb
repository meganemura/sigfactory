# frozen_string_literal: true

require "test_helper"
require "sigfactory/contracts"

# The types that Signatures writes for the keywords of a GraphQL `resolve`
# and the readers of an input object, from what a booted app would answer
# and from the places its code names (GraphqlUses).
class GraphqlTypesTest < Minitest::Test
  Facts = Sigfactory::Facts
  CONTRACTS = Sigfactory::Contracts.shipped.select { _1.forwards.include?(Sigfactory::Signatures::GRAPHQL) }.freeze
  RUBY = <<~RUBY
    class AddLine
      def resolve(count:, line:, note: nil, size: "S") = count
    end
  RUBY

  def row(owner, name, reads, **rest) = Facts::GraphqlArgument.new(owner:, name:, reads:, empty: false, absent: false, enum: false, default: false, ahead: [], reason: nil, **rest)

  def rows
    { arguments: [row("AddLine", "count", ["::Integer"]), row("AddLine", "line", ["::LineInput"]), row("AddLine", "note", ["::String"], empty: true, absent: true, default: true),
                  row("AddLine", "size", ["\"M\"", ":small"], absent: true, enum: true, default: true)],
      readers: [row("LineInput", "note", ["::String"], empty: true), row("LineInput", "quantity", ["::Integer"])] }
  end

  # The namespace of the input object, whose readers graphql-ruby makes.
  def input
    order = Shop.facts.namespaces.find { _1.name == "Order" }
    methods = %w[note quantity].map { |name| order.defined_methods.first.with(name:, singleton: false, visibility: "public", parameters: []) }
    order.with(name: "LineInput", superclass: "Object", includes: [], extends: [], defined_methods: [], generated_methods: methods, record: nil)
  end

  # What a def gives an argument that the query leaves out.
  DEFAULTS = { "default AddLine#note" => "nil", "default AddLine#size" => ":small" }.freeze

  # The signatures of the two classes.
  def written(uses = {}, digest: nil, **changed)
    graphql = Facts::Graphql.new(broken: nil, unchecked: nil, schemas: ["ShopSchema"], family: ["AddLine", "LineInput"], declaring: [], **rows, **changed)
    bodies = CONTRACTS.flat_map(&:premises).map { Facts::Body.new(gem: _1.gem, version: "0", path: _1.path, key: _1.key, digest: digest || _1.bodies.first, state: "active", detail: nil) }
    places = DEFAULTS.merge(uses).transform_keys { "#{Sigfactory::Signatures::GRAPHQL} #{_1}" }
    writer = Sigfactory::Signatures.of(Shop.facts.with(graphql:, bodies:, namespaces: Shop.facts.namespaces + [input]), Shop.declarations, Sigfactory::Outline.of(RUBY), CONTRACTS, written: places)
    writer.values.join[/class ::AddLine.*?^end/m].to_s + writer.values.join[/class ::LineInput.*?^end/m].to_s
  end

  def test_each_argument_has_the_class_of_its_declared_type
    text = written
    assert_includes text, "(count: ::Integer, line: ::LineInput, ?note: ::String?, ?size: (\"M\" | :small))"
    assert_includes text, "%a{pure} def quantity: () -> ::Integer\n"
    assert_includes text, "%a{pure} def note: () -> ::String?\n"
  end

  LEFT = "(count: untyped, line: untyped, ?note: untyped, ?size: untyped)"

  # A schema that takes a variable of another type, and a query with no
  # validation, bring a nil to an argument that the app requires.
  def test_a_required_argument_has_no_type_where_a_query_may_skip_the_check
    [written(unchecked: "ShopSchema takes a variable of another type"), written({ "nil" => "app/models/order.rb:3" })].each do |text|
      assert_includes text, "(count: untyped, line: untyped, ?note: ::String?, ?size: untyped)"
      assert_match(/def quantity: \(\) \?\{.*untyped$/, text)
      assert_includes text, "def note: () -> ::String?\n"
    end
  end

  def test_nothing_has_a_type_where_the_way_to_resolve_is_not_the_read_one
    assert_includes written(broken: "ShopSchema rescues StandardError"), LEFT
    assert_includes written({ "any" => "app/models/order.rb:3" }), LEFT
    assert_includes written({ "unseen" => "app/models/order.rb:3" }), LEFT
    assert_includes written(digest: "another body"), LEFT
  end

  # What a place in the app's code takes, by what it does.
  # graphql-ruby runs the block of `field`, `argument`, and an enum's
  # `value` on what it makes, so a call in it is not one on the class
  # around it, and it answers what the app's own field class adds.
  def test_the_block_of_a_macro_runs_on_what_it_makes
    order = Shop.facts.namespaces.find { _1.name == "Order" }
    method = ->(name, singleton) { order.defined_methods.first.with(name:, singleton:, visibility: "public", parameters: []) }
    made = ->(name, superclass, *methods) { order.with(name:, superclass:, includes: [], extends: [], defined_methods: methods, generated_methods: [], record: nil) }
    added = [made.call("BaseField", "GraphQL::Schema::Field", method.call("guarded_by", false)), made.call("BaseObject", "GraphQL::Schema::Object", method.call("field", true), method.call("value", false))]
    outside = [made.call("GraphQL::Schema::Field", nil, method.call("argument", false)), made.call("GraphQL::Schema::Object", nil, method.call("field", true))].map { Facts::Outside.new(namespace: _1, library: "graphql", app_methods: []) }
    files = Sigfactory::Signatures.of(Shop.facts.with(namespaces: Shop.facts.namespaces + added, outside: Shop.facts.outside + outside), Shop.declarations)
    text = files.values.join
    self_type = "[self: ::Sigfactory::GraphqlDefinition]"
    assert_equal ["argument", "guarded_by"], files.fetch("_graphql.rbs").scan(/def (\w+):/).flatten
    base = text[/class ::BaseObject.*?^end/m]
    assert_match(/def self\.field: .*#{Regexp.escape(self_type)}/, base)
    refute_match(/def value: .*self:/, base)
    assert_match(/def argument: .*#{Regexp.escape(self_type)}/, text[/class ::GraphQL::Schema::Field.*?^end/m])
    refute Sigfactory::Signatures.of(Shop.facts, Shop.declarations).key?("_graphql.rbs")
  end

  def test_a_place_takes_only_what_it_may_change
    {
      "argument count" => ["(count: untyped, line: ::LineInput,", "quantity: () -> ::Integer"],
      "argument quantity" => ["(count: ::Integer, line: ::LineInput,", "def quantity: () ?{"],
      "enums" => ["(count: ::Integer, line: ::LineInput, ?note: ::String?, ?size: untyped)"],
      "resolve line" => ["(count: ::Integer, line: untyped,", "quantity: () -> ::Integer"],
      "resolve any" => [LEFT, "quantity: () -> ::Integer"],
      "inputs" => ["(count: ::Integer, line: ::LineInput,", "def quantity: () ?{", "def note: () ?{"],
      "written AddLine#count" => ["(count: untyped, line: ::LineInput,"],
      "default AddLine#size" => ["?note: ::String?, ?size: untyped)"]
    }.each do |key, held|
      text = written({ key => key.start_with?("default") ? "" : "app/models/order.rb:3" })
      held.each { assert_includes text, _1, key }
    end
  end

  # A keyword that a query always gives has the default of its def only
  # where a call of the app's own may leave it out.
  def test_the_default_of_a_def_counts_where_a_call_may_leave_the_keyword_out
    given = [row("AddLine", "size", [":small"], default: true), row("AddLine", "note", ["::String"], default: true)]
    called = { "called" => "app/models/order.rb:3" }
    assert_includes written(arguments: given), "?note: ::String, ?size: :small)"
    assert_includes written(called.merge("default AddLine#size" => ":large"), arguments: given), "?note: untyped, ?size: (:small | :large))"
    # Beside plain classes a default counts by its class.
    assert_includes written(called.merge("default AddLine#note" => "\"none\""), arguments: [row("AddLine", "note", ["::Integer"], default: true)]), "?note: (::Integer | ::String)"
    # A def with no default never runs without the keyword.
    assert_includes written(called), "(count: ::Integer,"
  end

  def test_a_resolve_that_answers_first_has_a_text_to_read
    given = [row("AddLine", "count", ["::Integer"], ahead: ["Loud"])]
    assert_includes written(arguments: given), "(count: untyped,"
    assert_includes written({ "defined Loud" => "app/models/loud.rb:2" }, arguments: given), "(count: ::Integer,"
  end

  def test_a_reason_of_the_booted_app_and_a_class_no_signature_declares
    known = rows.fetch(:arguments)
    text = written(arguments: [known.first.with(reads: nil, reason: "the argument has a prepare"), known[1].with(reads: ["::Nowhere"]), *known.drop(2)])
    assert_includes text, "(count: untyped, line: untyped, ?note: ::String?"
  end
end
