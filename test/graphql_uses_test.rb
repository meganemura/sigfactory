# frozen_string_literal: true

require "test_helper"
require "sigfactory/rails/graphql_uses"

# Where the app's code may hand a GraphQL resolver or an input object a
# value that the declarations do not say, by what each place takes away.
class GraphqlUsesTest < Minitest::Test
  Uses = Sigfactory::GraphqlUses
  BOOTED = "app/graphql/add_line.rb"
  LATER = "app/models/changer.rb"

  # A row for each text that defines a resolve, and one for the first call
  # that may leave a keyword out, come with most cases, so a test of their own
  # holds them.
  def found(texts) = all(texts).reject { |kind, _| kind.start_with?("defined ") || kind == "called" }

  def all(texts, mixed = Set.new)
    texts = { BOOTED => "", LATER => "" }.merge(texts)
    boot = Sigfactory::ClosedWorld.boot(texts, {}, Sigfactory::Redefined.definitions(texts))
    family = Set["ShopSchema", "AddLine", "BaseMutation", "LineInput", "SizeEnum", "Schema", "Resolver", "InputObject"]
    writes = Sigfactory::FormWrites::Known.new(ran: Set[BOOTED], boot:, mixed:, family:, held: family | ["Order", "OrdersController"], declaring: Set["BaseArgument"])
    Uses.of(texts, Uses::Known.new(writes:, schemas: Set["ShopSchema", "Schema"], inputs: Set["LineInput"]))
  end

  def booted(text) = found({ BOOTED => text })
  def later(text) = found({ LATER => text })

  # What each text takes, all on its first line.
  def assert_takes(kinds)
    kinds.each { |code, kind| assert_equal(kind ? { kind => "#{LATER}:1" } : {}, later(code), code) }
  end

  # The booted app says which declarations a `visible?` may hide, so only one
  # that it did not run counts.
  def test_a_visible_that_the_boot_did_not_run
    assert_takes("argument.define_singleton_method(:visible?) { false }" => "unseen", "def argument.visible?(context) = false" => "unseen", "BaseArgument.class_eval { def visible?(context) = false }" => "unseen",
                 "BaseArgument.class_eval \"def visible?(context) = false\"" => "unseen", "class ShopSchema; def self.visible?(member, context) = false; end" => "unseen", "record.send(:alias_method, :visible?, :hidden?)" => "unseen",
                 "class Page; def visible? = true; end" => nil, "page.visible?" => nil, "pages.select(&:visible?)" => nil)
    assert_empty booted("class BaseArgument\n  def visible?(context) = super\n  define_method(:visible?) { |context| super(context) }\nend")
    flags = { LATER => "module Flags\n  def visible?(context) = false\nend" }
    assert_empty all(flags)
    assert_equal({ "unseen" => "#{LATER}:2" }, all(flags, Set["Flags"]))
    assert_equal({ "unseen" => "#{LATER}:2" }, all(flags, nil))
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

  def test_a_call_that_leaves_a_keyword_out_and_the_defs_there_are
    ["m.resolve", "m.resolve(count: 1)", "m.send(:resolve)", "x.send(n)\nA = :resolve", "list.map(&:resolve)"].each { |text| assert_includes all(LATER => text), "called", text }
    ["promise.resolve(3)", "x.send(n)", "resolved"].each { |text| refute_includes all(LATER => text), "called", text }
    assert_equal ["defined A::B", "resolve count", "called"].sort, all(BOOTED => "class A::B\n def resolve(count: 1) = super\nend").keys.reject { _1.start_with?("default") }.sort
    refute_includes all(BOOTED => "class A\n def resolve(**rest) = super\nend"), "called"
  end

  def test_what_a_super_hands_up
    {
      "def resolve(count:, a:)\n count = count.to_s\n super\n end" => { "written AddLine#count" => "#{BOOTED}:2", "resolve count" => "#{BOOTED}:4" },
      "def resolve(**a)\n super\n end" => {}, "def resolve(**a)\n a[:count] = 1\n super\n end" => { "resolve any" => "#{BOOTED}:4" },
      "def resolve(count:, note: (count = 'x'))\n super\n end" => { "written AddLine#count" => "#{BOOTED}:2", "default AddLine#note" => "", "resolve count" => "#{BOOTED}:3", "resolve note" => "#{BOOTED}:3" },
      "def resolve(count:, note: (binding.local_variable_set(:count, 'x')))\n super\n end" => { "written AddLine#count" => "#{BOOTED}:2", "written AddLine#note" => "#{BOOTED}:2", "default AddLine#note" => "", "resolve count" => "#{BOOTED}:3", "resolve note" => "#{BOOTED}:3" },
      "def resolve(**a)\n binding.local_variable_get(:a)[:count] = 1\n super\n end" => { "resolve any" => "#{BOOTED}:4" },
      "def resolve(count:)\n send(:binding).local_variable_set(:count, 'x')\n super\n end" => { "written AddLine#count" => "#{BOOTED}:2", "resolve count" => "#{BOOTED}:4" },
      "def resolve(count:)\n method('binding').call.local_variable_set(:count, 'x')\n super\n end" => { "written AddLine#count" => "#{BOOTED}:2", "resolve count" => "#{BOOTED}:4" },
      "def resolve(count:)\n super(count: 'x')\n end" => { "resolve count" => "#{BOOTED}:3" }, "def ready?(count:)\n super(count: 'x')\n end" => {}
    }.each { |body, kinds| assert_equal kinds, booted("class AddLine\n #{body}\nend"), body }
  end

  def test_a_query_with_no_validation
    assert_takes "ShopSchema.execute(q, validate: false)" => "nil", "ShopSchema.execute(q, **o)" => "nil", "ShopSchema.execute(q, variables: v, context: c)" => nil,
                 "o.save(validate: false)" => nil, "before_save :validate" => nil
  end

  # An option that turns the validation off is one that the text spells, or
  # one that it hides.
  def test_the_options_of_a_query_that_the_text_does_not_spell
    assert_takes "ShopSchema.multiplex(list)" => "nil", "ShopSchema.multiplex([{ query: q, variables: v }])" => nil, "ShopSchema.multiplex([{ query: q, validate: false }])" => "nil",
                 "ShopSchema.multiplex(all.map { |one| { query: one[:query], context: c } })" => nil, "ShopSchema.multiplex(all.map { |one| next h if one; { query: q } })" => "nil",
                 "list = all.map { |one| { query: one } }; ShopSchema.multiplex(list, context: c)" => nil, "list = all.map { |one| { query: one } }; list << h; ShopSchema.multiplex(list)" => "nil",
                 "GraphQL::Query.new(s, q, **h)" => "nil", "s.query_class.new(s, q, **h)" => "nil", "[Class.new(GraphQL::Query), k.new(s, q, **h)]" => "nil", "k.new(s, q, **h)" => nil,
                 "query.validate &&= false" => "nil", "query.validate, x = false, 1" => "nil", "use GraphQL::Subscriptions, validate_update: false" => "nil",
                 "query.instance_variable_set(:@validate, false)" => "nil"
    assert_takes "[GraphQL::Query, Order.new(**h)]" => nil, "[GraphQL::Query, k.new(**h)]" => "nil"
  end

  def test_a_name_that_a_call_takes_from_the_def_around_it
    assert_equal({ "resolve v" => "#{LATER}:2" }, later("class A\n def resolve(v:) = send(:resolve, v: 1)\nend"))
    assert_equal({ "resolve any" => "#{LATER}:2" }, later("class A\n def resolve(v:) = public_send(__method__, v: 1)\nend"))
    assert_takes "AddLine.define_method(:load_count) { |v| v }" => "argument count", "AddLine.class_eval(\"def load_count(v) = v\")" => "argument count", "log(:load_count)" => nil
  end

  def test_an_input_object_that_the_app_makes
    assert_takes "Types::LineInput.new(nil, ruby_kwargs: {}, context: nil, defaults_used: [])" => "inputs", "LineInput.coerce_input(h, c)" => "inputs"
    assert_equal({ "any" => "#{BOOTED}:3" }, booted("class AddLine\n def ready?(**)\n  @prepared_arguments[:x] = 1\n end\nend"))
  end
end
