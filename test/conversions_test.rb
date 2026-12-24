# frozen_string_literal: true

require "test_helper"
require "sigfactory/rails/conversions"

class ConversionsTest < Minitest::Test
  def strange(text) = Sigfactory::Conversions.strange("app/models/box.rb" => text).keys

  def test_a_conversion_that_a_text_gives_by_name
    {
      "Struct.new(:to_i)" => %w[to_i], "Data.define(:amount, :to_s)" => %w[to_s], "OpenStruct.new(to_i: \"raw\")" => %w[to_i],
      "attr_reader :to_f" => %w[to_f], "define_method(\"to_d\") { 1 }" => %w[to_d], "alias to_i label" => %w[to_i], "alias_method :to_s, :code" => %w[to_s],
      "send(:define_method, :to_i) { 1 }" => %w[to_i], "send(:attr_accessor, :to_i)" => %w[to_i], "def_delegator :@code, :upcase, :to_i" => %w[to_i],
      "def_delegator :@code, :to_s, :to_i" => %w[to_i], "define_method(:method_missing) { |*| 1 }" => %w[to_i to_f to_d]
    }.each { |text, names| assert_equal names, strange(text), text }
  end

  # An OrderedOptions gives back what a writer stored, under any name.
  def test_a_value_that_a_writer_stores_under_the_name
    {
      "options.to_i = \"none\"" => %w[to_i], "options&.to_f = nil" => %w[to_f], "options.to_s ||= :none" => %w[to_s], "options.to_i &&= \"none\"" => %w[to_i], "options.to_i += 1" => %w[to_i],
      "options.to_i, @rest = \"none\", 1" => %w[to_i], "options.public_send(:to_i=, \"none\")" => %w[to_i], "options.send(\"to_i=\", \"none\")" => %w[to_i], "options.send(:\"to_\#{kind}=\", \"none\")" => %w[to_i to_f to_d to_s],
      "writer = \"to_\" + \"i\"; options.send(\"\#{writer}=\", 1)" => %w[to_i]
    }.each { |text, names| assert_equal names.sort, strange(text).sort, text }
    ["to_i = 3", "options.total = 3", "options.to_i == 3", "options.send(\"\#{name}=\", 3)", "options.to_i.zero?"].each { |text| assert_empty strange(text), text }
  end

  def test_a_text_with_bytes_that_are_no_text_says_nothing
    assert_empty strange(%q(broken = "caf\xFF".dup.force_encoding("UTF-8")))
  end

  def test_a_body_with_an_end_that_does_not_show_the_class
    {
      "def to_i = \"many\"" => %w[to_i], "def to_s\n  return :none if empty?\n  super\nend" => %w[to_s], "def to_s = open? ? :open : super" => %w[to_s],
      "def to_f = 1" => %w[to_f], "def to_i = code" => %w[to_i], "def to_i = CODE" => %w[to_i], "def to_i = @code" => %w[to_i], "def to_i\n  code = 1\n  code\nend" => %w[to_i],
      "def to_i = 3 * 1.5" => %w[to_i], "def to_i = \"raw\".freeze" => %w[to_i], "def to_i = Integer(\"x\") rescue \"none\"" => %w[to_i], "def to_i = code.to_s" => %w[to_i],
      "def to_i\n  return 1, 2\nend" => %w[to_i], "def to_i = to_i" => %w[to_i], "def to_s = flag && \"a\"" => %w[to_s],
      "def to_i = Integer(code)\ndef Integer(value) = value" => %w[to_i]
    }.each { |text, names| assert_equal names, strange(text), text }
  end

  # A name counts however its literal spells it, and in code that a string
  # holds where some text runs one.
  def test_a_name_that_a_search_of_the_text_does_not_find
    ['alias_method :"to_\x69", :label', 'alias :"to_\x69" label', 'attr_reader "to_\i"', 'attr_reader "to_" "i"', 'attr_reader :"to_#{"i"}"', "attr_reader \"to_\\\ni\"",
     'class_eval "def to_i = :many"', 'class_eval "def t\x6f_i = :many"', "class_eval <<~CODE\n  def to_i\n    \#{body}\n  end\nCODE", 'instance_eval "attr_reader :to_i"'].each do |text|
      assert_equal %w[to_i], strange(text), text
    end
    ['alias_method :"\x49nteger", :label', 'alias_method "Int" "eger", :label', 'class_eval "alias \x49nteger label"'].each do |text|
      assert_equal %w[to_i], strange("def to_i = Integer(code)\n#{text}"), text
    end
    assert_equal %w[to_i to_f to_d to_s], strange("def method_missing(*) = 1\nObject.const_get(\"Basic\\x4fbject\")")
    ['"it says def to_i = :many"', 'class_eval "def to_i = 3"', 'class_eval "value.to_i"', 'value.send(:"to_\x69")', '"a\n#{b}"'].each { |text| assert_empty strange(text), text }
  end

  # A call that makes a method counts unless its text shows another name.
  def test_a_call_that_makes_a_method_under_a_name_it_does_not_show
    every = %w[to_i to_f to_d to_s]
    ["class_eval 'alias_method :\"to_\\x69\", :x'", 'alias_method "to_" + "i", :x', "alias_method name, :x", "define_method(name) { 1 }", "define_singleton_method(name) { 1 }", "send(:define_method, name) { 1 }",
     'send("define_" + "method", name) { 1 }', "class_eval code", "class_eval \"def \#{name} = 1\"", "class_eval \"\#{code}\"", "class_eval \"alias \#{name} x\"", "send(:class_eval, code)", "box.instance_eval(code)",
     "method(:define_method).call(name)", "attr_reader(*names)", "attr_accessor name", "def_delegator :@a, :b, name", "Struct.new(*names)", "Data.define(name)", 'alias_method ["to", "i"].join("_"), :x',
     "NAMES.each { |name| define_method(name) { 1 } }", "%i[a b].each { |name| name = other; define_method(name) { 1 } }", 'class_eval "def to_" + "i = 1"'].each do |text|
      names = strange(text)
      assert names == every || names == ["to_i"], "#{text}: #{names}"
    end
    assert_equal %w[to_i], strange("class_eval 'alias_method :\"to_\\x69\", :x'")
    assert_equal %w[to_i], strange('alias_method "to_" + "i", :x')
    assert_equal every, strange("define_method(\"to_\#{kind}\") { 1 }")
    ["define_method(\"\#{name}?\") { 1 }", "alias_method :\"plain_\#{name}\", name", "define_method(:label) { 1 }", "%i[a b].each { |name| define_method(name) { 1 } }", "class_eval \"def \#{name}=(value)\\n  1\\nend\"",
     "class_eval \"def label = \#{body}\"", "send(name, 1)", "send(\"\#{name}=\", 1)", "instance_eval(&block)", "class_eval { attr_reader :a }", "attr_reader :a, :b", "Struct.new(:a, keyword_init: true)", "Box.new(*names)",
     "alias_method :label, name"].each { |text| assert_empty strange(text), text }
  end

  # The name of a call that makes a method counts wherever a text hands it on.
  def test_the_name_of_a_call_that_makes_a_method
    every = %w[to_i to_f to_d to_s]
    ["op = :alias_method; send(op, \"to_\" + \"i\", :x)", "op = \"alias_method\"; send(op, a, b)", "%i[alias_method].each { |op| send(op, a, b) }", "OPS = { make: :define_method }", "codes.each(&:class_eval)",
     "alias make define_method", "alias_method :make, :define_method", "def_delegator :@a, :define_method, :make", "send(:send, :alias_method, a, b)", "instance_method(op = :define_method)",
     "op = \"alias_\#{kind}\"; send(op, a, b)", "op = \"alias_\" + \"method\"; send(op, a, b)", "op = %w[alias method].join(\"_\"); send(op, a, b)", "op = (\"alias_\" + \"method\").to_sym", "op = +\"alias_\"; op << \"method\"; send(op, a, b)",
     "op = \"ALIAS_METHOD\".downcase; send(op, a, b)", "op = \"%s_method\" % \"alias\"; send(op, a, b)", "op = <<~NAME.strip\n  alias_method\nNAME\nsend(op, a, b)", "send(\"ALIAS_METHOD\".downcase, a, b)"].each do |text|
      assert_equal every, strange(text), text
    end
    ["send(op, a)", "send(:alias_method, :label, :x)", "send(:define_method, :label) { 1 }", "respond_to?(:define_method)", "private :define_method", "\"\#{a}_\#{b}\"", "send(name + \"s\", a)", "label = \"A b\".downcase\nsend(op, a)",
     "op = \"A b\".downcase\nsend(op, 1)", "op = params[:op]\nsend(op, a)"].each { |text| assert_empty strange(text), text }
  end

  # A macro makes a reader under the name it is handed, so a name put
  # together from literals counts whatever takes it.
  def test_a_macro_that_makes_a_reader
    every = %w[to_i to_f to_d to_s]
    ["class_attribute (\"to_\" + \"i\").to_sym", "config_accessor (\"to_\" + \"i\").to_sym", "singleton_class.class_attribute %w[to i].join(\"_\")", "macro_of_a_gem \"to_\" + \"i\"", "macro_of_a_gem \"to_\#{\"i\"}\"", "class_attribute :to_i",
     "delegate :i, to: :code, prefix: :to", "delegate :i, to: :to, prefix: true", "delegate :i, to: :code, prefix: name", "store_accessor :to, :i, prefix: true"].each { |text| assert_equal %w[to_i], strange(text), text }
    ["class_attribute name", "mattr_accessor name", "cattr_reader(*names)", "thread_mattr_accessor name", "attr_internal name", "redefine_method(name) { 1 }", "attribute name, :string", "alias_attribute name, :code", "store_accessor :data, *names",
     "has_one name", "attribute \"TO_I\".downcase", "macro_of_a_gem :\"to_\#{name}\"", "op = :class_attribute", "delegate name, to: :code, prefix: :to"].each { |text| assert_equal every, strange(text), text }
    ["class_attribute :a, default: value", "delegate :a, to: :code, prefix: true", "delegate name, to: :code", "attribute :a, :integer", "has_many :lines, dependent: :destroy", "type = :attribute", "store_accessor :a, :b, suffix: true",
     "%i[a b].each { |name| class_attribute name }", "class_attribute \"a_\#{name}\"", "value.public_send(\"to_\#{kind}\")", "value.send((\"to_\" + kind).to_sym)", "value.respond_to?(\"to_\#{kind}\")", "\"go_to_\#{name}\"", "\"\#{a}_\#{b}\""
    ].each { |text| assert_empty strange(text), text }
  end

  # A conversion that ends with a call of Kernel shows the class only where
  # no text gives the name of that method to anything else.
  def test_a_method_of_kernel_that_a_text_replaces
    ["alias Integer replacement", "undef Integer", "undef code, Integer", "alias_method :Integer, :replacement", "define_method(\"Integer\") { \"none\" }", "define_method(:Integer) { \"none\" }",
     "%i[Integer].each { |name| define_method(name) { 1 } }", "{ Integer: :code }.each { |to, from| alias_method to, from }", "def self.Integer(value) = value", "class_eval \"alias Integer code\"",
     "class_eval <<~CODE\n  def Integer(*) = 1\nCODE"].each do |text|
      assert_includes Sigfactory::Conversions.strange("app/a.rb" => "def to_i = Integer(code)", "lib/b.rb" => text).keys, "to_i", text
    end
    ["def `(command) = 42", "alias ` label", "define_method(:`) { |command| 42 }", "class_eval \"def `(command) = 42\""].each do |text|
      assert_equal %w[to_s], Sigfactory::Conversions.strange("app/a.rb" => "def to_s = `true`", "lib/b.rb" => text).keys, text
    end
    assert_empty Sigfactory::Conversions.strange("app/a.rb" => "def to_s = `true`", "lib/b.rb" => "`ls \#{name}`")
    assert_equal %w[to_i], strange("alias raise replacement\ndef to_i = raise")
    ["alias_method (\"ra\" + \"ise\").to_sym, :label", "class_attribute (\"ra\" + \"ise\").to_sym", "config_accessor %w[ra ise].join", "alias :\"ra\#{part}\" label", "macro_of_a_gem \"ra\" + \"ise\"", "alias_method \"\#{part}e\", :label",
     "define_method(\"rai\#{part}\") { 1 }", "class_eval \"def ra\#{part}(*) = 1\"", "class_eval \"alias ra\#{part} label\"", "def_delegator :@code, :label, \"ra\" + \"ise\"", "op = \"ALIAS_METHOD\".downcase\nsend(op, \"ra\" + \"ise\", :label)",
     "class Line < Fiber\nend"].each do |text|
      assert_equal %w[to_i], Sigfactory::Conversions.strange("app/a.rb" => "def to_i = raise", "lib/b.rb" => text).keys, text
    end
    ["value.send(\"ra\" + \"ise\")", "alias_method :label, (\"ra\" + \"ise\").to_sym", "\"\#{count} items\"", "raise \"no \#{name}\"", "class_attribute \"a_\#{name}\"", "raise ArgumentError, \"no \" + name"].each do |text|
      assert_empty Sigfactory::Conversions.strange("app/a.rb" => "def to_i = raise", "lib/b.rb" => text), text
    end
    assert_equal %w[to_s], strange("def String(value) = value\ndef to_i = Integer(code)\ndef to_s = String(code)")
    ["Integer(3)", "::Integer", "value.is_a?(Integer)", "alias number Integer", "\"an Integer of it\"", "# alias Integer code", "Kernel.Integer(3)", "alias Float code"].each do |text|
      assert_empty Sigfactory::Conversions.strange("app/a.rb" => "def to_i = Integer(code)", "lib/b.rb" => text), text
    end
  end

  # A block on the last call may leave it with a value of its own.
  def test_a_block_that_leaves_the_call_it_is_on
    ["def to_i = super { break \"none\" }", "def to_i = super() { |v| break \"none\" if v }", "def to_i = value.to_i { break \"none\" }", "def to_i = Integer(code) { next \"none\" }",
     "def to_i\n  super do\n    list.each { throw :done, \"none\" }\n  end\nend", "def to_i = super { return \"none\" }"].each { |text| assert_equal %w[to_i], strange(text), text }
    assert_equal %w[to_i to_f to_d], strange("def method_missing(name, *) = super { break 1 }")
    ["def to_i = super { |value| log(value) }", "def to_i = super(&nil)", "def to_i = super { return 3 }", "def to_i\n  list.each { break 1 }\n  super\nend"].each { |text| assert_empty strange(text), text }
  end

  def test_a_body_whose_every_end_shows_the_class
    [
      "def to_s = value.to_s", "def to_s = nil", "def to_s = \"\#{a} b\"", "def to_s\n  return if empty?\n  \"a\"\nend", "def to_s = super", "def to_s = String(name)", "def to_s\nend",
      "def to_i = 3", "def to_i = (cents / 100).to_i", "def to_i = Integer(code) rescue 0", "def to_i = raise(NotImplementedError)", "def to_d = BigDecimal(\"3\")", "def to_f = open? ? 1.5 : value&.to_f"
    ].each { |text| assert_empty strange(text), text }
  end

  def test_a_name_that_gives_no_object_a_conversion
    [
      "list.map(&:to_i)", "list.map(:to_i)", "value.send(:to_i)", "value.respond_to?(:to_d)", "delegate :to_s, :to_i, to: :name", "def_delegator :@name, :to_s",
      "def_delegator :@name, :to_s, :to_s", "def_delegator :@name, :to_s, :label", "def_delegators :@name, :to_s, :to_i", "alias inspect to_s", "alias_method :label, :to_s", "undef to_s",
      "def label = :none", "value.to_i", "\"to_i of it\""
    ].each { |text| assert_empty strange(text), text }
  end

  def test_a_method_missing_answers_what_its_object_has_no_method_for
    assert_equal %w[to_i to_f to_d], strange("def method_missing(name, *) = @all[name]")
    assert_equal %w[to_i to_f to_d], strange("def method_missing(name, *)\n  return 1 if name == :one\n  super\nend")
    assert_equal %w[to_i to_f to_d to_s], strange("class Box < BasicObject\n  def method_missing(name, *) = @all[name]\nend")
    assert_empty strange("def method_missing(name, *)\n  log(name)\n  super\nend")
  end
end
