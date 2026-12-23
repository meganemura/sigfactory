# frozen_string_literal: true

require "test_helper"
require "sigfactory/graphql_uses"

# Where the app's code may hand a GraphQL resolver or an input object a
# value that the declarations do not say, by what each place takes away.
class GraphqlUsesTest < Minitest::Test
  Uses = Sigfactory::GraphqlUses
  BOOTED = "app/graphql/add_line.rb"
  LATER = "app/models/changer.rb"

  def found(texts)
    texts = { BOOTED => "", LATER => "" }.merge(texts)
    boot = Sigfactory::ClosedWorld.boot(texts, Set.new, Sigfactory::Redefined.definitions(texts))
    family = Set["ShopSchema", "AddLine", "BaseMutation", "LineInput", "SizeEnum", "Schema", "Resolver", "InputObject"]
    writes = Sigfactory::FormWrites::Known.new(ran: Set[BOOTED], boot:, mixed: Set.new, family:, held: family | ["Order", "OrdersController"], declaring: Set["BaseArgument"])
    Uses.of(texts, Uses::Known.new(writes:, schemas: Set["ShopSchema", "Schema"], inputs: Set["LineInput"]))
  end

  def booted(text) = found({ BOOTED => text })
  def later(text) = found({ LATER => text })

  # What each text takes, all on its first line.
  def assert_takes(kinds)
    kinds.each { |code, kind| assert_equal(kind ? { kind => "#{LATER}:1" } : {}, later(code), code) }
  end

  def test_what_the_boot_ran_changes_nothing
    text = <<~RUBY
      module Mutations
        class AddLine < BaseMutation
          argument :count, Integer
          field :x, String do
            argument :y, Integer, prepare: ->(value, _) { value }
          end
          def resolve(count:, note: nil, z: 3, w: now) = count
        end
      end
    RUBY
    assert_equal({ "default Mutations::AddLine#note" => "nil", "default Mutations::AddLine#z" => "::Integer", "default Mutations::AddLine#w" => "" }, booted(text))
  end

  # A name counts however its literal spells it, and in code that a string
  # holds.
  def test_a_name_that_its_literal_hides
    plain = later("x.public_send(:argument, :count, String)")
    refute_empty plain
    ['x.public_send(:"argum\x65nt", :count, String)', 'x.public_send("argu" "ment", :count, String)'].each { |code| assert_equal plain, later(code), code }
    ['eval("m.res\x6flve(count: 1)")', 'eval("m.res" "olve(count: 1)")', 'eval("m.resolve(count: #{value})")'].each { |code| assert_equal "#{LATER}:1", later(code)["any"], code }
    refute_empty later('x.public_send(:"validat#{"e"}=", false)')
    assert_equal later("x.public_send(:validate=, false)"), later('x.public_send(:"validat#{"e"}=", false)')
  end

  def test_a_declaration_after_the_boot
    assert_takes "AddLine.argument :count, String" => "argument count", "AddLine.argument :orderId, String" => "any", "AddLine.argument :a, String, as: :b" => "any",
                 "class T < BaseMutation; argument :count, String; end" => "argument count", "class AddLine; def load_count(x) = 1; end" => "argument count",
                 "ShopSchema.rescue_from(X) { 1 }" => "any", "class OrdersController; rescue_from(X) { 1 }; end" => nil,
                 "ShopSchema.allow_legacy_invalid_variable_usages(true)" => "any",
                 "class S < GraphQL::Schema; end" => "any", "Class.new(ShopSchema)" => "any", "x.value(3)" => "enums", "eval(\"m.resolve(count: 1)\")" => "any"
    assert_equal({ "argument q" => "#{BOOTED}:3" }, booted("class AddLine < BaseMutation\n field :x, String do\n  argument :y, Integer, prepare: ->(v, c) { AddLine.argument(:q, String) }\n end\nend"))
  end

  def test_a_call_of_resolve
    assert_takes "m.resolve(count: 3)" => "resolve count", "m.resolve(**h)" => "resolve any", "promise.resolve(3)" => nil, "f.resolve(o, a, c)" => "resolve any",
                 "m.send(:resolve, count: 1)" => "resolve count", "m.method(:resolve).call(count: 1)" => "resolve any",
                 "delegate :resolve, to: :x" => nil, "delegate :resolve, to: :x, prefix: true" => "resolve any"
  end

  # A name that some text spells may be the one a call takes from a value.
  def test_a_call_that_takes_its_method_from_a_value
    assert_equal({ "any" => "#{LATER}:2" }, later("A = :argument\nx.send(n, 1, 2)"))
    assert_equal({ "resolve any" => "#{LATER}:2" }, later("A = :resolve\nx.send(n, count: 1)"))
    assert_empty later("x.send(n, count: 1)")
  end

  def test_what_a_super_hands_up
    {
      "def resolve(count:, a:)\n count = count.to_s\n super\n end" => { "written AddLine#count" => "#{BOOTED}:2", "resolve count" => "#{BOOTED}:4" },
      "def resolve(**a)\n super\n end" => {}, "def resolve(**a)\n a[:count] = 1\n super\n end" => { "resolve any" => "#{BOOTED}:4" },
      "def resolve(count:)\n super(count: 'x')\n end" => { "resolve count" => "#{BOOTED}:3" }, "def ready?(count:)\n super(count: 'x')\n end" => {}
    }.each { |body, kinds| assert_equal kinds, booted("class AddLine\n #{body}\nend"), body }
  end

  def test_a_query_with_no_validation
    assert_takes "ShopSchema.execute(q, validate: false)" => "nil", "ShopSchema.execute(q, **o)" => "nil", "ShopSchema.execute(q, variables: v, context: c)" => nil,
                 "o.save(validate: false)" => nil, "before_save :validate" => nil
  end

  def test_an_input_object_that_the_app_makes
    assert_takes "Types::LineInput.new(nil, ruby_kwargs: {}, context: nil, defaults_used: [])" => "inputs", "LineInput.coerce_input(h, c)" => "inputs"
    assert_equal({ "any" => "#{BOOTED}:3" }, booted("class AddLine\n def ready?(**)\n  @prepared_arguments[:x] = 1\n end\nend"))
  end
end
