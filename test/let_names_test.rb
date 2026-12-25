# frozen_string_literal: true

require "test_helper"
require "sigfactory/names/let_names"

# The names that a send of a spec can call by where `let` gives them.
class LetNamesTest < Minitest::Test
  SHARED = "spec/requests/signed_spec.rb"
  ORDERS = "spec/requests/orders_spec.rb"
  SEND = "before { send(verb, path) }"
  LET = 'let(:verb) { "get" }'

  def of(send = SEND, lets = LET, more = {}, unread = [])
    texts = { SHARED => "RSpec.shared_examples(\"signed\") do\n  #{send}\nend\n", ORDERS => "RSpec.describe \"orders\" do\n  #{lets}\n  it_behaves_like \"signed\"\nend\n", **more }
    Sigfactory::LetNames.of(texts, unread).sent.fetch(SHARED, {}).values
  end

  def test_each_let_of_the_name_gives_one
    assert_equal [["get"]], of
    assert_equal [%w[get post]], of(SEND, "#{LET}\n  let!(:verb) { :post }").map(&:sort)
    ["it(\"x\") { self.send(verb, path) }", "context(\"y\") do\n before do\n get(\"/\")\n __send__(verb) if path\n end\n end", "after(:each) { expect(public_send(verb, path)).to be }"].each { assert_equal [["get"]], of(_1), _1 }
    assert_equal [["get"]], of(SEND, LET, { "lib/words.rb" => "def read(verb) = verb\n" })
    assert_equal [["get"]], of(SEND, LET, { "app/models/words.rb" => "class Words\n  def method_missing(name) = name\nend\n" })
    assert_equal %w[verb let let! shared_examples before], Sigfactory::LetNames.of({ SHARED => "RSpec.shared_examples(\"signed\") { #{SEND} }\n", ORDERS => "RSpec.describe(\"x\") { #{LET} }\n" }).asked
  end

  # A text that no one could parse may name the method where the word stands
  # by itself.
  def test_a_text_that_no_one_could_parse
    assert_equal [["get"]], of(SEND, LET, {}, ["verbose: false\n", "a_verb: \xFF\n"])
    ["say(:verb)\n", "\xFFverb: 1\n", "def verb<%= x %>\n"].each { assert_empty of(SEND, LET, {}, [_1]), _1 }
  end

  # A stub may put another value in place of what the let gives, under a name
  # that its text does not spell.
  def test_a_stub_of_a_name_the_text_does_not_spell
    stub = ->(text) { of(SEND, LET, { "spec/a_spec.rb" => "RSpec.describe(\"a\") do\n#{text}\nend\n" }) }
    ["before { allow(self).to receive(ENV.fetch(\"NAME\")).and_return(1) }", "before { allow(self).to receive_messages(JSON.parse(\"{}\")) }", "before { allow(late).to receive(name) }", "before { stubs(name) }",
     "before { allow(self).to receive_messages(name => 1) }", "before { allow(self).to receive_messages(**all) }", "before { allow_any_instance_of(described_class).to receive(name) }", "before { allow(self).to receive(\"ve\#{x}\") }",
     "before { stub_const(\"Me\", self); allow(Me).to receive(name) }", "before { Shop::Me = self; allow(Me).to receive(name) }", "Me = self\nbefore { allow(Shop::Me).to receive(name) }", "before { stub_const(late, self); allow(Me).to receive(name) }", "before { stub_const(\"A::M\#{x}\", self); allow(Me).to receive(name) }", "before { Object.send(:const_set, :Me, self); allow(Me).to receive(name) }",
     "before { allow(RSpec::ExampleGroups::A).to receive(name) }", "before { allow_any_instance_of(::RSpec::Core::ExampleGroup).to receive(name) }"].each { assert_empty stub.(_1), _1 }
    ["before { allow(self).to receive(:other).with(name).and_return(1) }", "before { allow(Order).to receive(name) }", "before { stub_const(\"Me\", 1); allow(Order).to receive(name) }", "before { stub_const(\"\#{described_class}::LIMIT\", 1); allow(Order).to receive(name) }", "before { %w[a b].each { |m| allow_any_instance_of(Shop::Logger).to receive(m) } }", "before { allow(late).to receive_messages(size: name) }"].each { assert_equal [["get"]], stub.(_1), _1 }
  end

  # Where a def is handed the name, what its callers write counts.
  def test_a_stub_of_a_name_that_a_def_is_handed
    text = ->(call, body = "allow(target).to receive(method).and_wrap_original { |original| original.call }", more = "") { "RSpec.describe(\"a\") do\n  def fail_first(target, method)\n    #{body}\n  end\n  it(\"x\") { #{call} }\n  #{more}\nend\n" }
    held = ->(*given) { of(SEND, LET, { "spec/a_spec.rb" => text.(*given) }) }
    right = "fail_first(Order, :create)"
    assert_equal [["get"]], held.(right)
    assert_equal [["get"]], held.(right, "allow(target).to receive(method)", "it(\"y\") { row.send(name) }")
    ["fail_first(self, :verb)", "fail_first(self, name)", "fail_first(*rows)", "fail_first(Order, :create); send(:fail_first, self, name)", "fail_first(Order, \"create\")"].each { assert_empty held.(_1), _1 }
    ["method = late\n allow(target).to receive(method)", "late { 1 }\n allow(target).to receive(method)", "while late\n allow(target).to receive(method)\n end", "binding.local_variable_set(:method, 1)\n allow(target).to receive(method)", "allow(target).to receive(late)"].each { assert_empty held.(right, _1), _1 }
    # Ruby calls it by another name, or no text does.
    assert_empty held.("Stub.new(self, :verb)", "", "end\nclass Stub\n  def initialize(target, method) = target.instance_eval { allow(self).to receive(method) }")
    assert_empty held.("Stub.new(self, :verb)", "", "end\nclass Stub\n  def initialize(target, method)\n    allow(target).to receive(method)\n  end")
    assert_empty held.("late")
    ["it(\"y\") { row.send(name, self, late) }", "it(\"y\") { send(name, *rows) }", "alias other fail_first"].each { assert_empty held.(right, "allow(target).to receive(method)", _1), _1 }
  end

  # Self is no example there, or another object is what the send runs on.
  def test_a_send_that_does_not_run_on_an_example
    ["send(verb, path)", "def go = send(verb, path)", "before { late.send(verb, path) }", "before { late.instance_eval { send(verb, path) } }", "before { -> { send(verb, path) } }",
     "around { send(verb, path) }", "let(:x) { send(verb, path) }", "late { send(verb, path) }", "before { send(verb(1), path) }", "before { send(\"\#{verb}\", path) }"].each { assert_empty of(_1), _1 }
    assert_empty Sigfactory::LetNames.of({ "lib/a.rb" => "before { send(verb, path) }\nlet(:verb) { \"get\" }\n" }).sent
  end

  def test_another_place_that_spells_the_name
    ['ENV["LATE"]', "super()", 'puts 1; "get"', '"get#{late}"', '"no name"', '%w[get]'].each { assert_empty of(SEND, "#{LET}\n  let(:verb) { #{_1} }"), _1 }
    ["let(:verb, &LATE)", "let(:verb)", "let(:verb) { |x| \"get\" }", "let(late) { 1 }", "let(*late) { 1 }", "send(:let, late) { 1 }", "subject(:verb) { late }", "def verb = late", "attr_reader :verb", "before { verb.replace(late) }",
     "before { late(verb) }", "before { self.verb = late }", "before { x.verb += 1 }", "alias verb late", "alias_method \"verb\", :late", "LATE = \"verb << late\"", "define_method(:verb) { late }",
     "before { receive(:verb) }"].each { assert_empty of(SEND, "#{LET}\n  #{_1}"), _1 }
    assert_empty of(SEND, "")
    assert_empty of(SEND, LET, { "spec/support/late.rb" => "module Late\n  def method_missing(*) = late\nend\n" })
    assert_empty of(SEND, LET, { "spec/support/late.rb" => "module Late\n  define_method(:method_missing) { |*| late }\nend\n" })
    assert_empty of(SEND, LET, {}, ["def verb ="])
  end
end
