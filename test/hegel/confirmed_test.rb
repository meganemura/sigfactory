# frozen_string_literal: true

require "test_helper"
require "hegel"
require "sigfactory/confirmed"

# Whatever stands in the texts, one place that may give the name to an object
# is enough to end the evidence, and calls alone leave it.
class HegelConfirmedTest < Minitest::Test
  include Hegel::Syntax::Methods

  DENIALS = Sigfactory::Facts::Denials.new(methods: [%w[note]], types: { "Order" => [[0], [0]] }, constants: [], uncalled: %w[nubmer], templates: {})
  FACTS = Data.define(:denials, :models, :route_helpers).new(denials: DENIALS, models: [], route_helpers: [])
  PLAIN = ["order.nubmer", "order.note", "def note = 1", "attr_reader :shelf", "extend Comparable", "%w[a b].each { |one| puts one }", "define_method(:label) { 1 }", "# nubmer", "puts \"numbers\""].freeze
  GIVES = ["def nubmer = 1", "attr_reader :nubmer", "alias nubmer note", "def order.nubmer = 1", "Order.select(\"COUNT(*) nubmer\")", "class_eval \"def nubmer = 1\"", "%w[nub].each { |one| define_method(\"\#{one}mer\") { 1 } }",
           "def fill(name) = self.class.define_method(name) { 1 }", "def fill(name) = singleton_class.attr_accessor(name)", "def fill(one) = one.extend(Comparable)", "def fill(text) = instance_eval(text)", "order.respond_to?(:nubmer)"].freeze

  def test_one_place_that_may_give_the_name_ends_the_evidence
    Hegel.test(test_cases: 200) do |tc|
      lines = tc.draw(arrays(sampled_from(PLAIN), max_size: 6))
      assert_equal "no_method", evidence(lines), lines.inspect

      gives = tc.draw(sampled_from(GIVES))
      place = tc.draw(integers(min_value: 0, max_value: lines.size))
      assert_nil evidence(lines.dup.insert(place, gives)), gives
    end
  end

  private

  def evidence(lines)
    texts = { "app/desk.rb" => "class Desk\n  def go(order) = order.nubmer\nend\n", "app/shelf.rb" => "class Shelf\n#{lines.map { "  #{_1}\n" }.join}end\n" }
    found = Sigfactory::Diagnostic.new(path: "app/desk.rb", line: 2, column: 24, severity: "error", id: "Ruby::NoMethod", message: "Type `::Order` does not have method `nubmer`",
                                       model: nil, kind: nil, name: nil, nil_read: nil, suggestion: nil)
    Sigfactory::Confirmed.new(FACTS, -> { texts }, -> { [] }) { texts[_1] }.by(found)
  end
end
