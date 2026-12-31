# frozen_string_literal: true

# Which lists and tables under a constant keep the elements of their literal.
# Each form of MOVED runs as written, and leaves a value of another class in
# the list of the constant, or in a copy that has the constant's type.
require "test_helper"
require "sigfactory/literal_constants"

class ConstantElementsTest < Minitest::Test
  KEPT = "::Array[::String]"
  PLAIN = "::Array[untyped]"

  def type(*texts, value: '["a", "b"]', templates: [], others: [], answered: ->(*) { false }, readable: %w[Shop::KINDS Shop::MORE])
    texts = ["class Shop\n  KINDS = #{value}\nend\n", *texts].each_with_index.to_h { |text, index| ["lib/#{index}.rb", text] }
    Sigfactory::LiteralConstants.types(texts, templates, others, answered:, readable:)["Shop::KINDS"]
  end

  def test_key_arrays_require_reads_that_do_not_copy_the_array
    keys = '{"a" => 1}.keys.freeze'
    %w[reverse first(1) last(1) take(1) sort uniq slice(0,1) [0..1]].each do |copy|
      call = copy.start_with?("[") ? copy : ".#{copy}"
      assert_equal PLAIN, type("Shop::KINDS#{call} << :other", value: keys), copy
    end
    assert_equal PLAIN, type("list = Shop::KINDS.reverse\nlist << :other", value: keys)
    assert_equal PLAIN, type("Shop::KINDS.reverse << :other", value: '{"a" => 1}.keys.sort')
    assert_equal KEPT, type("Shop::KINDS.fetch(0).upcase", value: keys)
    assert_equal KEPT, type("Shop::KINDS[0]", value: keys)
    assert_equal KEPT, type("Shop::KINDS.first", value: keys)
    assert_equal KEPT, type("Shop::KINDS.reverse")
  end

  def test_keys_of_a_hash_literal
    assert_equal "::Array[::Symbol]", type(value: "({a: unknown, b: 2}).keys")
    assert_equal KEPT, type(value: '{"a" => 1}.keys.freeze')
    assert_equal "::Array[::Integer?]", type(value: "{1 => :a, nil => :b}.keys")
    assert_equal PLAIN, type(value: "{a: 1, **more}.keys")
    assert_equal PLAIN, type(value: "{unknown => 1}.keys")
    assert_equal PLAIN, type(value: "{}.keys")
    assert_equal PLAIN, type("Shop::KINDS << 1", value: "{a: 1}.keys")
    refute_equal KEPT, type("class Hash\n def keys = [1]\nend", value: '{"a" => 1}.keys')
    assert_equal PLAIN, type(value: "{a: 1}.keys", answered: ->(name, *) { name == "keys" })
  end

  READS = ["Shop::KINDS[0]", "Shop::KINDS.fetch(9) { :none }", "Shop::KINDS.first", "Shop::KINDS.index(\"a\")", "Shop::KINDS.map(&:upcase)", "Shop::KINDS.find { _1 }",
           "[*Shop::KINDS]", "Shop::KINDS.size", "class Shop\n  def a = KINDS.sample\nend", "Shop::KINDS + [1]", "Shop::KINDS&.last"].freeze

  def test_a_list_that_code_only_reads_keeps_its_elements
    READS.each { assert_equal KEPT, type(_1), _1 }
  end

  def test_to_h_can_return_the_original_hash_when_no_block_arrives
    change = "class Shop\n  def self.edit(&) = KINDS.to_h(&)[:extra] = :other\n  edit\nend"
    assert_equal "::Hash[untyped, untyped]", type(change, value: "{a: 1}")
    assert_equal "::Hash[untyped, untyped]", type(change, value: "({a: 1})")
    assert_equal "::Hash[untyped, untyped]", type(change, value: "({a: 1, b: nil}).compact")
    assert_equal "::Hash[untyped, untyped]", type("Shop::KINDS.to_h(&callback&.method(:pair))[:extra] = :other", value: "{a: 1}")
    [" { |k, v| [k, v] }", "(&->(k, v) { [k, v] })"].each do |block|
      assert_equal "::Hash[untyped, ::Integer]", type("Shop::KINDS.to_h#{block}[:extra] = :other", value: "{a: 1}")
    end
  end

  MOVED = ["Shop::KINDS << 1", "Shop::KINDS[0] = 1", "Shop::KINDS[0] ||= 1", "Shop::KINDS[0], b = 1, 2", "Shop::KINDS.push(1)", "Shop::KINDS.map!(&:to_sym)",
           "kinds = Shop::KINDS\nkinds << 1", "[Shop::KINDS].each { _1 << 1 }", "add(Shop::KINDS)", "def kinds = Shop::KINDS\nkinds << 1", "Shop::KINDS.each { _1 }.push(1)",
           "Shop::KINDS.each_with_index { _1 }.push(1)", "Shop::KINDS.to_a << 1", "Shop::KINDS.dup << 1", "Shop::KINDS.tap { _1 << 1 }", "Shop::KINDS.then { _1 << 1 }", "Shop::KINDS.itself << 1",
           "Shop::KINDS.select.each_entry.size", "Shop::KINDS.replace([1])", "Shop::KINDS.concat([1])", "Shop::KINDS.freeze.dup << 1", "Shop::KINDS.public_send(:<<, 1)",
           "Shop::KINDS.method(:<<).call(1)", "case 1\nwhen Shop::KINDS then 1\nend", "Shop::OTHER = Shop::KINDS\nShop::OTHER << 1", "->(kinds = Shop::KINDS) { kinds << 1 }.call",
           "Shop.const_get(:KINDS) << 1", "Object.const_get(\"Shop::KINDS\") << 1", "Shop.const_get(Shop.constants.first) << 1", "Shop.constants.map { Shop.const_get(_1) }.each { |each| each << 1 }",
           "\"Shop::KINDS\".constantize << 1", "name.constantize << 1", "[name].map(&:constantize).first << 1", "send(:const_get, name) << 1", "ObjectSpace.each_object(Array) { _1 << 1 }",
           "class Late\n  KINDS = [1]\nend\nLate::KINDS << nil", "Shop.class_eval { self::KINDS << 1 }", "Shop::KINDS => list\nlist << 1",
           "class Shop\n  SAME = KINDS = [\"a\"]\n  SAME << 1\nend", "class Shop\n  add(KINDS ||= [\"a\"])\nend", "Shop::KINDS.inject { |all, kind| all.size + kind.size }",
           "Shop::KINDS.reduce(&:+)"].freeze

  def test_a_list_that_code_may_change_or_copy_has_no_elements
    MOVED.each { refute_equal KEPT, type(_1), _1 }
  end

  def test_parentheses_keep_the_same_elements_and_the_same_limits_on_reads
    list = '((["a", "b"]))'
    assert_equal KEPT, type(value: list)
    assert_equal KEPT, type(value: "#{list}.freeze")
    assert_equal "::Hash[untyped, ::Integer]", type(value: "({a: 1})")
    assert_equal PLAIN, type(value: "([unknown])")
    assert_equal "::Hash[untyped, untyped]", type("Shop::KINDS[:a] = nil", value: "({a: 1})")
    MOVED.each { refute_equal KEPT, type(_1, value: list), _1 }
  end

  # Nobody adds to a frozen list, so a name of it does no harm.
  def test_a_frozen_list_may_be_reached_by_a_name
    ["name.constantize", "Shop.const_get(name)"].each { assert_equal KEPT, type(_1, value: '["a"].freeze'), _1 }
    assert_equal PLAIN, type("Shop::KINDS.dup << 1", value: '["a"].freeze')
  end

  # The value of such a lookup is a class.
  def test_a_lookup_whose_value_answers_as_a_class_reaches_no_list
    ["name.constantize.new", "name.constantize.insert_all!(rows)", "Kernel.const_get(\"Shop\")"].each { assert_equal KEPT, type(_1), _1 }
  end

  def test_a_template_or_another_file_that_names_the_list
    assert_equal KEPT, type(templates: ["<p><%= kinds %></p>"])
    assert_equal PLAIN, type(templates: ["<% Shop::KINDS << 1 %>"])
    assert_equal PLAIN, type(templates: ["<%= name.constantize %>"])
    assert_equal PLAIN, type(others: ["Shop::KINDS: 1"])
  end

  def test_a_reader_that_the_texts_define_may_hand_the_list_on
    assert_equal PLAIN, type("Shop::KINDS.first", answered: ->(name, *) { name == "first" })
    assert_equal PLAIN, type("name.constantize.where", answered: ->(name, *) { name == "where" })
  end

  CLASSES = "class Shop\n  class Crate\n  end\n  class Note\n  end\nend\n"

  # The type of a list of classes, or of objects, where the booted app holds
  # these in it.
  def of(value, held, *texts, answered: ->(*) { false })
    texts = ["class Shop\n  KINDS = #{value}\nend\n", CLASSES, *texts].each_with_index.to_h { |text, index| ["lib/#{index}.rb", text] }
    Sigfactory::LiteralConstants.types(texts, answered:, readable: %w[Shop::KINDS], elements: { "Shop::KINDS" => held })["Shop::KINDS"]
  end

  def test_a_list_of_classes_and_one_of_objects
    crate = "singleton(::Shop::Crate)"
    both = %w[singleton(Shop::Crate) singleton(Shop::Note)]
    # `KINDS[key].new(1)` runs where the class that the key picks takes one
    # argument, and is refused where another class of the table takes none.
    assert_equal PLAIN, of("[Crate, Shop::Note]", both)
    assert_equal PLAIN, of("[\"a\", Crate]", both.first(1))
    assert_equal PLAIN, of("[Crate.new, Note.new]", %w[Shop::Crate Shop::Note])
    assert_equal "::Array[#{crate}]", of("[Crate]", both.first(1))
    assert_equal "::Hash[untyped, (#{crate} | nil)]".sub("(#{crate} | nil)", "#{crate}?"), of("{ a: Crate, b: nil }", both.first(1))
    assert_equal "::Array[::Shop::Crate]", of("[Crate.new, Crate.new]", %w[Shop::Crate])
    assert_equal "::Array[singleton(::Timeout::Error)]", of("[Timeout::Error]", %w[singleton(Timeout::Error)])
  end

  # `new` with no receiver in the body of a class, and a list made of the
  # elements of another.
  def test_objects_of_the_class_around_and_a_table_of_them
    texts = ->(body) { ["class Shop\n  class Crate\n    ALL = [new(1), Crate.new(2)]\n#{body}  end\nend\n"].each_with_index.to_h { |text, index| ["lib/#{index}.rb", text] } }
    paths = %w[Shop::Crate::ALL Shop::Crate::INDEX]
    types = lambda do |index, held = { "Shop::Crate::ALL" => %w[Shop::Crate], "Shop::Crate::INDEX" => %w[Shop::Crate] }, answered: ->(*) { false }|
      Sigfactory::LiteralConstants.types(texts.call("    INDEX = #{index}\n"), answered:, readable: paths, elements: held).values_at(*paths)
    end
    list, table = "::Array[::Shop::Crate]", "::Hash[untyped, ::Shop::Crate]"
    assert_equal [list, table], types.call("ALL.index_by(&:name)")
    assert_equal [list, table], types.call("ALL.select { |each| each.name }.index_by { |each| each.name }.freeze")
    assert_equal [list, list], types.call("ALL.sort_by(&:name).reverse")
    # What the block gives is no element, and neither is a pair of a table.
    assert_equal [list, PLAIN], types.call("ALL.map(&:name)")
    assert_equal [list, "::Hash[untyped, untyped]"], types.call("ALL.group_by(&:name)")
    assert_equal [list, PLAIN], types.call("ALL.index_by(&:name).sort_by(&:first)")
    assert_equal [PLAIN, "::Hash[untyped, untyped]"], types.call("ALL.index_by { |each| ALL << 1 }")
    assert_equal [PLAIN, "::Hash[untyped, untyped]"], types.call("ALL.index_by(&:name)", {})
    assert_nil types.call("ALL.index_by(&:name)", answered: ->(name, *) { name == "index_by" }).last
  end

  def test_a_list_of_classes_that_another_run_may_fill_otherwise
    held = %w[singleton(Shop::Crate)]
    assert_equal PLAIN, of("[Crate]", [])
    assert_equal PLAIN, of("[Crate]", %w[Shop::Crate])
    assert_equal PLAIN, of("[Crate, OTHER]", held)
    assert_equal PLAIN, of("[Crate, find(:note)]", held)
    assert_equal PLAIN, of("[Crate]", [*held, "singleton(Old::Crate)"])
    assert_equal PLAIN, of("[Crate]", held, "class Crate\nend\n")
    assert_equal PLAIN, of("[Crate]", held, "Shop::Crate = pick\n")
    assert_equal PLAIN, of("[Crate]", held, "Shop::KINDS << 1\n")
    assert_equal PLAIN, of("[Crate.new]", %w[Shop::Crate], answered: ->(name, *) { name == "new" })
    assert_equal PLAIN, of("[Crate.build]", %w[Shop::Crate])
  end

  # A constant that reads another has its elements only where the other keeps
  # them.
  def test_a_table_that_adds_to_another
    small = "class Shop\n  SMALL = { a: \"x\" }\n  MORE = SMALL.merge({ b: 1 })\nend\n"
    all = ->(*texts) { Sigfactory::LiteralConstants.types([small, *texts].each_with_index.to_h { |text, index| ["lib/#{index}.rb", text] }, answered: ->(*) { false }, readable: %w[Shop::SMALL Shop::MORE]) }
    assert_equal({ "Shop::SMALL" => "::Hash[untyped, ::String]", "Shop::MORE" => "::Hash[untyped, (::String | ::Integer)]" }, all.call)
    assert_equal({ "Shop::SMALL" => "::Hash[untyped, untyped]", "Shop::MORE" => "::Hash[untyped, untyped]" }, all.call("Shop::SMALL[:c] = :d\n"))
  end

  def test_an_element_the_text_does_not_show
    ["[\"a\", build]", "[\"a\", *more]", "[\"a\", Thing]", "[\"a\", Thing.new]", "[]", "[nil]"].each { assert_equal PLAIN, type(value: _1), _1 }
    assert_equal "::Array[::String?]", type(value: "[\"a\", nil]")
    assert_equal "::Array[::Array[untyped]]", type(value: "[[1], [\"a\"]]")
  end
end
