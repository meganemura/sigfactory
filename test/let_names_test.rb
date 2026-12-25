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
