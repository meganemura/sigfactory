# frozen_string_literal: true

require "test_helper"
require "hegel"
require "sigfactory/confirmed"

# Whatever lines stand around it, one question about a value that a query may
# not find is enough to say that somebody thought of the nil, and without
# one the finding stands.
class HegelConfirmedTest < Minitest::Test
  include Hegel::Syntax::Methods

  FACTS = Data.define(:denials, :models).new(denials: nil, models: [])
  QUIET = ["puts 1", "total = 2", "if params[:ready] then puts 3 end", "begin; puts 4; rescue IOError; end", "other = Customer.find(3)"].freeze
  PLAIN = (QUIET + ["[1].each { |one| puts one }", "log.info(order)", "note = order.number", "Shelf.fill"]).freeze
  QUESTIONS = ["return if order.nil?", "return unless order", "puts 5 if order && ready", "order&.touch", "raise unless order.present?", "order ||= build", "case order when nil then return end",
               "while order do break end", "puts(order ? 1 : 2)", "order = build", "kept = order || build", "check!(order)", "ready?(order)", "log(order)", "Order.create!(number: 1)", "order => { number: }"].freeze

  def test_one_question_ends_the_evidence
    Hegel.test(test_cases: 200) do |tc|
      before = tc.draw(arrays(sampled_from(QUIET), max_size: 4))
      after = tc.draw(arrays(sampled_from(PLAIN), max_size: 4))
      assert_equal "nothing_found", evidence(before, after)

      question = tc.draw(sampled_from(QUESTIONS))
      place = tc.draw(integers(min_value: 0, max_value: after.size))
      assert_nil evidence(before + [question], after), "ahead: #{question}"
      assert_nil evidence(before, after.dup.insert(place, question)), "behind: #{question}"
    end
  end

  private

  def evidence(before, after)
    lines = ["def go", "  order = Order.find_by(number: 1)", *before.map { "  #{_1}" }, "  order.note", *after.map { "  #{_1}" }, "end"]
    text = "class Desk\n#{lines.map { "  #{_1}\n" }.join}end\n"
    found = Sigfactory::Diagnostic.new(path: "app/desk.rb", line: before.size + 4, column: 10, severity: "error", id: "Ruby::NoMethod", message: "Type `(::Order | nil)` does not have method `note`",
                                       model: nil, kind: nil, name: nil, nil_read: nil, suggestion: nil)
    Sigfactory::Confirmed.new(FACTS, -> { { "app/desk.rb" => text } }) { text }.by(found)
  end
end
