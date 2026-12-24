# frozen_string_literal: true

require_relative "test_helper"
require "sigfactory/parameters"
require "sigfactory/names/settled_sends"

# The names that a send can take where every caller of its method writes one.
class SettledSendsTest < Minitest::Test
  S = Sigfactory::SettledSends

  BOX = "class Box\n  def relay(target) = send(target, 1)\nend\n"
  USER = "class User\n  def go = Box.new.relay(:size)\nend\n"

  # What the texts settle, where no library calls one of the methods, or
  # where passed gives what the libraries pass each.
  def of(texts, passed = [])
    texts = { "box.rb" => BOX, "user.rb" => USER }.merge(texts)
    S.of(texts, S.asked(texts.values).to_h { [_1, passed] })
  end

  def test_a_send_takes_what_each_caller_writes
    found = of({ "more.rb" => "Box.new.relay(:count)\n" })
    assert_equal({ ["box.rb", 2] => %w[size count] }, found.names)
    assert_equal({ "box.rb" => { BOX.index("target, 1") => %w[size count] } }, found.reads)
    assert_equal S::NONE, of({ "box.rb" => "class Box\n  def relay(target) = target\nend\n" }), "nothing is sent"
    keyword = of({ "box.rb" => "class Box\n  def relay(row, by:) = row.map { |each| each.public_send(by) }\nend\n", "user.rb" => "Box.new.relay([], by: :size)\n" })
    assert_equal({ ["box.rb", 2] => %w[size] }, keyword.names)
  end

  # A macro that runs its block for each name it is given.
  def test_a_send_of_each_argument_of_a_rest_parameter
    macro = "module Priced\n  def priced(*fields, **options)\n    fields.each do |field|\n      define_method(:shown) { |**args| send(field, **args) }\n    end\n  end\nend\n"
    names = ->(box, user, more = "") { of({ "box.rb" => box, "user.rb" => user, "more.rb" => more }).names[["box.rb", 4]] }
    user = "class Item\n  extend Priced\n  priced :price, :tax, as: :total\nend\n"
    assert_equal %w[price tax], names.(macro, user)
    assert_equal %w[price tax], names.(macro.sub(", **options", ""), user), "a hash is no name"
    assert_equal %w[price tax size], names.(macro, user, "Item.priced(:size)\nItem.priced\n")
    ["Item.priced(*names)", "Item.priced(name)", "Item.priced(\"size\")", "Item.priced({ size: 1 })", "Item.priced([:size])", "Item.priced(:send)"].each { assert_nil names.(macro, user, "#{_1}\n"), _1 }
    { "fields.each" => "(fields << other).each", "do |field|" => "do |field, other|", "|field|\n" => "|field|\n      field = other\n", "fields.each do" => "keep(fields); fields.each do", "|**args|" => "|field|" }.each do |from, to|
      assert_nil names.(macro.sub(from, to), user), to
    end
    texts = { "box.rb" => macro, "user.rb" => user }
    by = ->(passed) { S.of(texts, S.asked(texts.values).to_h { [_1, passed] }).names[["box.rb", 4]] }
    assert_equal %w[price tax], by.([[]]), "a library that passes nothing"
    [[[nil]], [["size"]], [nil]].each { assert_nil by.(_1) }
    assert_nil of({ "box.rb" => macro.sub("fields.each", "fields = other\n    fields.each"), "user.rb" => user }).names[["box.rb", 5]]
  end

  def test_a_send_that_chooses_among_written_names
    at = ->(name) { of({ "more.rb" => "x.send(#{name}, y)\n" }).names.fetch(["more.rb", 1], nil) }
    assert_equal %w[sub gsub], at.("first ? :sub : :gsub")
    assert_equal %w[sub gsub], at.("(case a when 1 then :sub else \"gsub\" end)")
    assert_equal [], at.("{ event: \"stop\" }")
    assert_nil at.("first ? :sub : other")
    assert_nil at.("first ? :sub : :send")
  end

  def test_a_caller_that_the_texts_do_not_show_settles_nothing
    { "a string, which can grow" => "Box.new.relay(\"size\")", "a computed name" => "Box.new.relay(name)", "a splat" => "Box.new.relay(*names)", "a block" => "Box.new.relay(:size) { 1 }",
      "a computed send" => "Box.new.send(name, value)", "a method object" => "Box.new.method(name).call(value)", "a second name" => "class Box\n  alias other relay\nend",
      "a symbol of the method" => "[:relay].each { |name| p name }", "a string of code with the method" => "p \"box.relay(x)\"", "a send handed on" => "p(box.method(:puts), :public_send)", "a send of another name" => "class Box\n  alias s send\nend",
      "a computed block" => "[box].each(&name)", "a computed string of code" => "box.instance_eval(code)", "a string of code with a computed send" => "box.instance_eval(\"send(a, b)\")",
      "a binding" => "code.binding", "a second def" => "class Low < Box\n  def relay(target) = super(name)\nend", "a def of send" => "class Box\n  def send(name, value) = super\nend",
      "an enumerator" => "box.enum_for(name, value).first", "an enumerator of a send" => "box.to_enum(:send, name, value).first", "a send of a send" => "box.public_send(kind, name, value)", "a send of a written name after one" => "box.public_send(kind, :size, value)",
      "a delegator with another name" => "def_delegator(:@box, name, :other)", "a delegate with a prefix" => "delegate(*names, to: :box, prefix: :other)", "a compiled string" => "RubyVM::InstructionSequence.compile(code).eval",
      "a compiler by its name" => "RubyVM.const_get(:InstructionSequence).compile(code).eval", "an assertion" => "assert_operator(box, name, value)", "an assertion of a list" => "assert_send([box, name, value])", "a controller's send" => "send_action(name, value)",
      "a fold by a computed name" => "[box, :x].inject(name)" }.each { |why, text| assert_empty of({ "more.rb" => text }).names, why }
  end

  def test_a_call_that_names_no_relay_settles_the_rest
    ["box.enum_for(:each, 1)", "box.to_enum", "delegate :size, :count, to: :box, prefix: true", "assert_operator 1, :<, count", "assert_send [box, :size]", "send_action :index", "box.public_send(name)", "box.public_send(name, 1, 2)", "box.public_send(\"\#{name}=\", value, 2)"].each do |text|
      assert_equal %w[size], of({ "more.rb" => text }).names[["box.rb", 2]], text
    end
  end

  # Rails joins the name of such a method itself.
  def test_a_relay_whose_name_a_library_may_join
    of = ->(name, more = "") { of({ "box.rb" => "class Box\n  def #{name}(target) = send(target, 1)\nend\n", "user.rb" => "box.#{name}(:size)\n", "more.rb" => more }).names }
    %w[before_ship ship_after].each { assert_empty of.(_1), _1 }
    assert_equal({ ["box.rb", 2] => %w[size] }, of.("clear_attribute"))
    assert_empty of.("clear_attribute", "attribute_method_prefix \"clear_\"")
    assert_empty of.("clear_attribute", "send(:attribute_method_affix, prefix: \"clear_\")")
  end

  def test_the_text_of_a_button_named_send
    press = "class RelayTest\n  def test_it\n    click_on \"send\"\n    page.click_button(\"send\")\n  end\nend\n"
    names = { ["box.rb", 2] => %w[size] }
    assert_equal names, of({ "test/relay_test.rb" => press }).names
    assert_empty of({ "app/relay.rb" => press }).names, "no test"
    assert_empty of({ "test/relay_test.rb" => press, "test/helper.rb" => "def click_on(name) = box.method(name)\n" }).names, "the app's own"
    assert_empty of({ "test/relay_test.rb" => press, "test/helper.rb" => "define_method(:click_on) { |name| name }\n" }).names, "one the app makes"
    ["click_on :send", "click_on \"send\", name", "click_on(\"send\") { 1 }", "click_on(*[\"send\"])", "press \"send\"", "box.method(:puts).click_on(\"send\", :size)"].each do |text|
      assert_empty of({ "test/relay_test.rb" => text }).names, text
    end
  end

  # A macro of a library takes the name of a method, as rescue_from does.
  def test_a_send_that_hands_a_macro_a_name
    box = ->(rest) { "class Box\n  def self.relay(target, other) = send(target, #{rest})\nend\n" }
    names = ->(rest) { of({ "box.rb" => box.(rest), "user.rb" => "Box.relay(:rescue_from, 1)\n" }).names }
    ["with: other", "before_add: \"a\#{other}\"", "{ with: other }"].each { assert_empty names.(_1), _1 }
    ["with: :x", "other", "by: other"].each { assert_equal({ ["box.rb", 2] => %w[rescue_from] }, names.(_1), _1) }
  end

  def test_a_parameter_that_may_change_settles_nothing
    { "a write" => "target = other; send(target, 1)", "a write in a condition" => "send(target, 1) if (target ||= other)", "a loop" => "for target in names do send(target, 1) end",
      "a rescue" => "begin; go; rescue => target; send(target, 1); end", "the parameter of a block" => "names.each { |target| send(target, 1) }", "a local of a block" => "names.each { |x; target| send(target, 1) }" }.each do |why, body|
      assert_empty of({ "box.rb" => "class Box\n  def relay(target)\n    #{body}\n  end\nend\n" }).names, why
    end
    assert_empty of({ "box.rb" => "class Box\n  def relay(target, more = (target = :other)) = send(target, 1)\nend\n" }).names, "a default that writes"
    assert_empty of({ "box.rb" => "class Box\n  def relay(target = :size) = send(target, 1)\nend\n" }).names, "an optional one"
  end

  def test_a_line_with_a_send_that_is_not_settled_is_left_out
    found = of({ "box.rb" => "class Box\n  def relay(target)\n    [send(target), send(other)]\n  end\nend\n" })
    assert_empty found.names
    assert_equal [%w[size]], found.reads.fetch("box.rb").values
  end

  def test_what_a_library_calls
    assert_empty of({}, [[nil]]).names, "one that passes as many"
    assert_empty of({}, [nil]).names, "one that may pass any number"
    refute_empty of({}, [[], [nil, nil]]).names, "Ruby raises on another number"
    assert_equal S::NONE, S.of({ "box.rb" => BOX, "user.rb" => USER }, {}), "a method the libraries were not asked about"
    assert_equal %w[Box*relay], S.asked([BOX, USER])
  end

  # Two methods that send by a value with as many arguments as the other
  # takes are settled together, or not at all.
  def test_methods_are_settled_together
    pair = "class Pair\n  def one(target) = send(target, 1)\n  def two(target) = send(target, 1)\nend\n"
    assert_equal({ ["pair.rb", 2] => %w[size], ["pair.rb", 3] => %w[count] }, of({ "pair.rb" => "#{pair}Pair.new.one(:size)\nPair.new.two(:count)\n", "box.rb" => "", "user.rb" => "" }).names)
    assert_empty of({ "pair.rb" => "#{pair}Pair.new.one(:size)\nPair.new.two(name)\n", "box.rb" => "", "user.rb" => "" }).names
  end

  # GivenNames has a rule of its own for a class method, and its names stand
  # also where a text keeps this rule from settling anything.
  def test_the_names_that_given_names_settles
    page = "class Page\n  def self.load(rows, side) = rows.public_send(side, 1)\nend\n"
    known = Sigfactory::GivenNames::Known.new(sent: { "page.rb" => [page, { page.index("side, 1") => %w[first last] }] }, libraries: Set.new)
    found = ->(more) { Sigfactory::GivenNames.knowing(known) { of({ "page.rb" => page, "more.rb" => more }) } }
    assert_equal({ ["page.rb", 2] => %w[first last], ["box.rb", 2] => %w[size] }, found.("").names)
    assert_equal({ ["page.rb", 2] => %w[first last] }, found.("code.binding").names)
    assert_empty found.("Page.send(name, 1)").names.except(["page.rb", 2])
  end

  # A name whose text gives its start or its end calls what fits it.
  def test_a_name_with_text_of_its_own
    page = "class Page\n  def set(row, by) = row.public_send(\"\#{by}?\", 1)\n  def held(item) = item\n  def held?(item) = item\nend\n"
    found = of({ "page.rb" => page })
    assert_equal({ ["page.rb", 2] => [["", "?", 1]] }, found.ends)
    assert_equal [], found.names.fetch(["page.rb", 2])
    page += "PNG = \"\\x89PNG\"\n"
    names = Sigfactory::Parameters.settled(Sigfactory::Parameters.names_in("page.rb", page), found)
    held = [Sigfactory::Facts::Parameter.new(kind: "req", name: :item)]
    why = ->(name) { Sigfactory::Parameters.in_part(Sigfactory::Parameters::Method.new(owner: "::Page", name: name, parameters: held, callers: ["::Page"], above: [], open: nil), Sigfactory::Parameters::Names.new(names)) }
    assert_nil why.("held")
    assert_equal "a call at page.rb:2 names the method it calls at run time", why.("held?")
    held *= 2
    assert_nil why.("held?"), "it takes two"
    assert_empty of({ "box.rb" => "", "user.rb" => "", "page.rb" => "x.send(\"\#{a}?\", x.send(b))" }).ends, "another send of the line is open"
  end

  # What the names and the strings do besides what a call of them says.
  def test_what_a_settled_name_or_string_can_still_do
    page = ->(body, more = "", takes = "by") { of({ "box.rb" => "", "user.rb" => "", "page.rb" => "class Page\n  def relay(#{takes}) = #{body}\n#{more}end\nPage.new.relay(#{takes.include?(",") ? ":size, :by" : ":size"})\n" }).names }
    assert_equal({ ["page.rb", 2] => ["size"] }, page.("send(by, 1)"))
    # Each of these takes the name of what it runs next, or makes an object.
    %i[public private to_enum alias_method new define_method instance_exec].each do |name|
      assert_empty of({ "box.rb" => "", "user.rb" => "", "page.rb" => "class Page\n  def relay(by) = send(by, 1)\nend\nPage.new.relay(:#{name})\n" }).names, name
    end
    # Another call of the line by a name that nothing settles.
    ["alias_method(*@pair)", "to_enum(@name, 1)", "method(@name)"].each { assert_empty page.("[send(by, 1), #{_1}]"), _1 }
    # The code of a string writes the parameter.
    assert_empty page.("[eval(\"by = @name\"), send(by, 1)]")
    assert_equal [["size"]], page.("[eval(\"to = @name\"), send(by, 1)]").values
    assert_empty page.("[class_eval(\"\#{word} = @name\"), new.send(by, 1)]", "", "by, word")
    # A string with a filled part calls the method with a value.
    macro = ->(given) { "  def self.macro(word)\n    class_eval \"def go = rel\#{word}(#{given})\"\n  end\n  macro :ay\n" }
    assert_equal [%w[size ay]], page.("send(by, 1)", macro.(":\#{word}")).values
    assert_empty page.("send(by, 1)", macro.("[:\#{word}].first"))
    # Ruby takes the last of two.
    keyed = ->(call) { of({ "box.rb" => "", "user.rb" => "", "page.rb" => "class Page\n  def relay(by:) = send(by, 1)\nend\nPage.new.relay(#{call})\n" }).names }
    assert_equal [["size"]], keyed.("by: :size").values
    assert_empty keyed.("by: :size, by: @name")
    assert_empty of({ "box.rb" => "", "user.rb" => "", "page.rb" => "class Page\n  def relay(by) = send(by, 1)\nend\nPage.new.relay(:size)\n", "a.rake" => "`rails runner 'Page.new.relay(ARGV[0])'`" }).names
  end


  MACRO = "class Base\n  def self.has(name, by: size)\n    class_eval \"def \#{name} = held_\#{name}(1)\"\n  end\nend\n"

  def test_the_code_of_a_string
    assert_equal({ ["base.rb", 3] => ["def body = held_body(1)"] }, of({ "box.rb" => "", "user.rb" => "", "base.rb" => MACRO, "page.rb" => "class Page < Base\n  has :body\nend\n" }).code)
    assert_empty of({ "box.rb" => "", "user.rb" => "", "base.rb" => MACRO, "page.rb" => "class Page < Base\n  has name\nend\n" }).code
    assert_equal S::NONE, of({ "box.rb" => "", "user.rb" => "", "base.rb" => MACRO.sub("held_", "has :other; send(x, 1); "), "page.rb" => "class Page < Base\n  has :body\nend\n" }), "code that calls the methods itself"
  end

  def test_a_text_that_no_one_parses
    assert_empty of({ "box.rb" => "", "user.rb" => "", "a.slim" => "== box.relay(name)\n" }).names, "it spells the method"
    assert_equal S::NONE, of({ "box.rb" => "", "user.rb" => "", "a.slim" => "== box.send(name, 1)\np\n  | a" }), "it calls by a value"
    refute_empty of({ "a.slim" => "== title\np\n  | a" }).names
    assert_empty of({ "a.html.erb" => "<p><%= Box.new.relay(name) %></p>" }).names
    assert_equal({ ["box.rb", 2] => %w[size count] }, of({ "a.html.erb" => "<p><%= Box.new.relay(:count) %></p>" }).names)
  end

  # Each name stands for its send among the names that may call a method,
  # and the calls of a string for the string.
  def test_the_names_that_the_callers_write
    texts = { "box.rb" => BOX, "user.rb" => USER }
    names = texts.flat_map { |path, text| Sigfactory::Parameters.names_in(path, text) }
    assert_includes names.map(&:how), "dynamic"
    settled = Sigfactory::Parameters.settled(names, of({}))
    assert_equal [%w[size symbol]], settled.map { [_1.name, _1.how] }.uniq
  end
end
