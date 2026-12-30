# frozen_string_literal: true

require "test_helper"
require "hegel"
require "sigfactory/refusals/empty_literals"

# The checker's request for the type of an empty list or hash.
class EmptyLiteralsTest < Minitest::Test
  include Hegel::Syntax::Methods

  # What `check` says in place of the request. The place of the literal is
  # marked with «».
  def left(marked, id: Sigfactory::EmptyLiterals::ID)
    before = marked[/\A.*?(?=«)/m]
    row = Sigfactory::Diagnostic.new(path: "a.rb", line: before.count("\n") + 1, column: before.lines.last.to_s.size, severity: "warning", id:,
                                     message: "Empty array doesn't have type annotation", model: nil, kind: nil, name: nil, nil_read: nil, suggestion: nil)
    Sigfactory::EmptyLiterals.left(row) { marked.delete("«»") }&.message
  end

  def test_an_empty_literal_that_runs_needs_no_type
    ["@seen = «[]»", "rows = «{}»\nrows[:a] = 1", "row.fetch(\"é\", «[]»).map { _1.strip }", "stub.returns(«[]»)", "assert_equal «[]», shop.orders",
     "params.permit(:a, tags: «[]»)", "«[]».map { _1.strip }", "«{}».merge(row).keys.first.upcase", "«[]».sum + 1"].each { assert_nil left(_1), _1 }
  end

  def test_a_template_s_text_holds_no_literal
    assert_nil left("<% [1].each do %>\n<p>«[]»")
  end

  def test_a_method_that_nil_lacks_on_an_element_is_said
    assert_equal "This array is empty, so `max` gives nil. nil has no method `+`.", left("«[]».max + 1")
    assert_equal "This hash is empty, so `[]` gives nil. nil has no method `upcase`.", left("puts(\n  «{}»[:a].upcase)")
    ["«[]».first.upcase", "«[]»[0].upcase", "«[]».at(0).upcase", "«[]».find { _1 > 1 }.upcase", "«{}».key(1).upcase", "«[]».max_by(&:size).upcase"].each { assert_match(/gives nil/, left(_1), _1) }
  end

  def test_a_nil_that_the_code_asks_for_or_hands_on_is_not
    ["«[]».first", "«[]».first&.upcase", "«[]».first.to_s", "«[]».first.nil?", "«[]».first.presence", "«[]».first || 1", "x = «[]».first\nx.upcase", "call(«[]».first).upcase"].each { assert_nil left(_1), _1 }
  end

  def test_a_read_that_gives_a_list_is_not
    ["«[]».first(2).map { _1 }", "«[]»[0, 1].size.succ", "«[]»[0..].map { _1 }", "«[]»[*at].upcase", "«[]»[at].upcase", "«[]».max(2).map { _1 }", "«[]».find.with_index { _1 }"].each { assert_nil left(_1), _1 }
  end

  def test_another_diagnostic_stays_as_it_is
    assert_equal "Empty array doesn't have type annotation", left("«[]».frist", id: "Ruby::NoMethod")
  end

  READS = ["first", "last", "max", "min", "sample", "pop", "shift", "at(0)", "[0]", "[:a]", "key(1)", "first(2)", "max(1)", "find { true }", "max_by { 1 }", "min_by(&:size)", "detect { true }", "sum", "size", "to_a", "itself", "find", "min_by"].freeze
  CALLS = ["+ 1", ".upcase", ".to_s", ".size", ".nil?", ".map { _1 }", ".to_a", ".fetch(0)", ".inspect", "&.upcase", " == 1", " & 1", " =~ /a/"].freeze

  # Ruby itself is the judge: what is said is what it raises.
  def test_what_is_said_is_what_ruby_raises
    Hegel.test do |tc|
      literal = tc.draw(sampled_from(%w[[] {}]))
      read = tc.draw(sampled_from(READS))
      call = tc.draw(sampled_from(CALLS))
      read = ".#{read}" unless read.start_with?("[")
      message = left("«#{literal}»#{read}#{call}") or next
      raised = assert_raises(NoMethodError) { eval("#{literal}#{read}#{call}", binding, __FILE__, __LINE__) }
      assert_nil raised.receiver
      assert_includes message, "nil has no method `#{raised.name}`"
    end
  end
end
