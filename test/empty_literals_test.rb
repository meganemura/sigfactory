# frozen_string_literal: true

require "test_helper"
require "hegel"
require "sigfactory/refusals/empty_literals"

# The checker's request for the type of an empty list or hash.
class EmptyLiteralsTest < Minitest::Test
  include Hegel::Syntax::Methods

  # Whether `check` leaves the request out. The place of the literal is
  # marked with «».
  def runs?(marked, id: Sigfactory::EmptyLiterals::ID)
    before = marked[/\A.*?(?=«)/m]
    row = Sigfactory::Diagnostic.new(path: "a.rb", line: before.count("\n") + 1, column: before.lines.last.to_s[/[^\n]*\z/].size, severity: "warning", id:,
                                     message: "Empty array doesn't have type annotation", model: nil, kind: nil, name: nil, nil_read: nil, suggestion: nil)
    Sigfactory::EmptyLiterals.runs?(row) { marked.delete("«»") }
  end

  def test_an_empty_literal_that_runs_needs_no_type
    ["@seen = «[]»", "rows = «{}»\nrows[:a] = 1", "row.fetch(\"é\", «[]»).map { _1.strip }", "stub.returns(«[]»)", "assert_equal «[]», shop.orders",
     "params.permit(:a, tags: «[]»)", "«[]».map { _1.strip }", "«{}».merge(row).keys.first.upcase", "«[]».sum + 1"].each { assert runs?(_1), _1 }
  end

  def test_a_template_s_text_holds_no_literal
    assert runs?("<% [1].each do %>\n<p>«[]»")
  end

  def test_a_method_that_nil_lacks_on_an_element_keeps_the_request
    ["«[]».max + 1", "puts(\n  «{}»[:a].upcase)", "«[]».first.upcase", "«[]»[0].upcase", "«[]».at(0).upcase", "«[]».find { _1 > 1 }.upcase", "«{}».key(1).upcase", "«[]».max_by(&:size).upcase",
     "«[]».max { 1 }.upcase", "«[]».dig(0).upcase", "«[]».slice(0).upcase", "«[]».inject { 1 }.upcase", "puts <<~TEXT\n  \#{«[]».max + 1}\nTEXT"].each { refute runs?(_1), _1 }
  end

  def test_a_nil_that_the_code_asks_for_or_hands_on_is_not
    ["«[]».first", "«[]».first&.upcase", "«[]».first.to_s", "«[]».first.nil?", "«[]».first || 1", "x = «[]».first\nx.upcase", "call(«[]».first).upcase"].each { assert runs?(_1), _1 }
  end

  def test_a_read_that_gives_a_list_is_not
    ["«[]».first(2).map { _1 }", "«[]»[0, 1].size.succ", "«[]»[0..].map { _1 }", "«[]»[*at].upcase", "«[]»[at].upcase", "«[]».max(2).map { _1 }", "«[]».find.with_index { _1 }", "«[]»[:a].upcase", "«[]».at(\"a\").upcase", "«[]».reduce(1) { 2 }.succ"].each { assert runs?(_1), _1 }
  end

  def test_another_diagnostic_stays_as_it_is
    refute runs?("notes = «[]»", id: "Ruby::NoMethod")
  end

  READS = ["first", "last", "max", "min", "sample", "pop", "shift", "at(0)", "[0]", "[:a]", "key(1)", "first(2)", "max(1)", "find { true }", "max_by { 1 }", "min_by(&:size)", "detect { true }", "sum", "size", "to_a", "itself", "find", "min_by", "dig(0)", "slice(0)", "slice(0, 1)", "reduce { 1 }", "inject(1) { 2 }", "[\"a\"]", "dig(:a)"].freeze
  CALLS = ["+ 1", ".upcase", ".to_s", ".size", ".nil?", ".map { _1 }", ".to_a", ".fetch(0)", ".inspect", "&.upcase", " == 1", " & 1", " =~ /a/"].freeze

  # Ruby itself is the judge: where the request stays, the code raises on nil.
  def test_a_request_stays_only_where_ruby_raises
    Hegel.test(test_cases: 500) do |tc|
      literal = tc.draw(sampled_from(%w[[] {}]))
      read = tc.draw(sampled_from(READS))
      call = tc.draw(sampled_from(CALLS))
      read = ".#{read}" unless read.start_with?("[")
      next if runs?("«#{literal}»#{read}#{call}")

      raised = assert_raises(NoMethodError) { eval("#{literal}#{read}#{call}", binding, __FILE__, __LINE__) }
      assert_nil raised.receiver
    end
  end
end
