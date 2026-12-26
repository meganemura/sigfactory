# frozen_string_literal: true

require "test_helper"
require "tmpdir"
require "sigfactory/contracts"
require "sigfactory/workspace"

# The types of a text that String#inquiry made and of the questions it
# answers. The small texts are read as Workspace reads an app's, and the
# signatures are written from the shop's facts.
class TextQuestionsTest < Minitest::Test
  C = Sigfactory::Contracts
  SHIPPED = C.shipped.select { _1.name.start_with?("activesupport/text_questions") }
  INQUIRER = "ActiveSupport::StringInquirer"
  EXPANSIONS = { "text_inquirer" => [{}], "text_questions" => [{ "accessor" => "paid?" }] }.freeze
  MEMBER = C.expand(SHIPPED, EXPANSIONS).flat_map(&:typed).fetch(0)
  KEYS = [MEMBER.method_name, *[MEMBER.name, *MEMBER.core.map { _1.split("#", 2).last }, "new"].map { Sigfactory::Signatures.call_key(MEMBER, _1) }, *MEMBER.makes.map { "#{C.factory(_1)}#new" }].freeze
  QUESTION = "#{INQUIRER}#paid?".freeze

  def facts(expansions = EXPANSIONS) = Shop.facts.with(expansions: Shop.facts.expansions.merge(expansions))

  def places(text)
    Dir.mktmpdir do |root|
      FileUtils.mkdir_p(File.join(root, "app/models"))
      File.write(File.join(root, "app/models/late.rb"), text)
      Sigfactory::Workspace.new(root, contracts: SHIPPED).send(:written_variables, ["app/models/late.rb"], facts)
    end
  end

  def inquirer(...) = signatures(...)[/^class ::ActiveSupport::StringInquirer\b[^\n]*\n.*?^end\n/m].to_s

  def signatures(expansions = EXPANSIONS, written: {}) = Sigfactory::Signatures.of(facts(expansions), Shop.declarations, Shop.outlines, SHIPPED, written:).values.join

  def reasons(expansions = EXPANSIONS, written: {})
    Sigfactory::Signatures.untyped(facts(expansions), Shop.declarations, Shop.outlines, SHIPPED, written:).filter_map { |owner, entry| entry.reason if owner == INQUIRER && entry.subject == "method paid?" }
  end

  def test_a_text_that_inquiry_made_answers_the_questions_of_the_files
    assert_includes signatures, "  def inquiry: () -> ::ActiveSupport::StringInquirer\n"
    assert_includes inquirer, "  def paid?: (*untyped, **untyped) ?{ (untyped) -> untyped } -> bool\n"
    assert_empty reasons
  end

  def test_the_questions_of_a_text
    assert_equal %w[draft? empty?], Sigfactory::Outline.questions("state.draft? || own? || !name&.empty? || self.name")
    assert_empty Sigfactory::Outline.questions("draft?")
  end

  def test_only_files_that_make_such_a_text_give_questions
    Dir.mktmpdir do |root|
      File.write(File.join(root, "order.rb"), "def free = total.zero?")
      space = Sigfactory::Workspace.new(root, contracts: SHIPPED)
      assert_empty space.send(:text_questions, ["order.rb"])
      File.write(File.join(root, "state.rb"), "def state = \"draft\".inquiry")
      assert_equal %w[zero?], space.send(:text_questions, ["order.rb", "state.rb"])
    end
  end

  def test_what_takes_the_type_of_the_text_away
    kept = ["def label = \"draft\".inquiry.paid?", "class Order\n  def ==(other) = 7\n  def self.new(_) = 7\nend", "def label(name) = name.to_s"]
    assert_empty(kept.select { |text| KEYS.any? { places(text).key?(_1) } })
    lost = ["class String\n  def inquiry = 7\nend", "class String\n  def ==(other) = 7\nend", "def (ActiveSupport::StringInquirer).new(_) = 7",
            "def swap(made)\n  def made.new(_) = 7\nend", "ActiveSupport.send(:remove_const, :StringInquirer)", "String.define_method(:inquiry) { 7 }",
            "ActiveSupport::StringInquirer.prepend(Module.new { def ==(other) = 7 })", "class Symbol\n  def [](*) = 7\nend"]
    assert_empty(lost.reject { |text| KEYS.any? { places(text).key?(_1) } })
  end

  def test_a_definition_of_the_question_takes_its_type_away
    lost = ["class ActiveSupport::StringInquirer\n  def paid? = 7\nend", "class String\n  def paid? = 7\nend", "class Object\n  def paid? = 7\nend",
            "def swap(state)\n  def state.paid? = 7\nend", "def swap(state) = state.define_singleton_method(:paid?) { 7 }",
            "ActiveSupport::StringInquirer.include(Module.new { def paid? = 7 })"]
    assert_empty(lost.reject { places(_1).key?(QUESTION) })
    refute places("class Order\n  def paid? = 7\nend").key?(QUESTION)
    assert_includes inquirer(written: { QUESTION => "app/models/late.rb" }), "  def paid?: (*untyped, **untyped) ?{ (untyped) -> untyped } -> untyped\n"
    assert_match(/app\/models\/late\.rb may/, reasons(written: { QUESTION => "app/models/late.rb" }).first)
  end

  def test_the_questions_rest_on_the_text
    without = EXPANSIONS.merge("text_inquirer" => [])
    refute_match(/def inquiry: .*StringInquirer/, signatures(without))
    refute_match(/def paid\?: .* -> bool/, inquirer(without))
    assert_match(/String#inquiry/, reasons(without).first)
  end
end
