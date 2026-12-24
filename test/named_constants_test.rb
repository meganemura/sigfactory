# frozen_string_literal: true

require "test_helper"

# Which constants a `new` is written on that can hold no class of the app.
class NamedConstantsTest < Minitest::Test
  def built(text, line: 1, more: {}, classes: ["Box"], **row)
    call = Sigfactory::Parameters::Call.new(path: "a.rb", line:, name: "new", kind: "untyped", receiver: "const", receiver_type: "untyped", reached: [],
                                            arguments: [["int", "::Integer"]], keywords: {}, spread: nil, placed: nil).with(**row)
    every = { "a.rb" => text }.merge(more)
    Sigfactory::NamedConstants.new({ "a.rb" => text }, every, Sigfactory::Elsewhere.renamed(every), classes).building(call).receiver_type
  end

  def test_a_constant_that_no_text_of_the_app_makes_is_a_class_of_its_own
    assert_equal "singleton(::Gone::Tool)", built("Gone::Tool.new(1)")
    assert_equal "singleton(::JbuilderTemplate)", built("json ||= JbuilderTemplate.new(self); json.name h(user.name)")
    assert_equal "singleton(::Tool)", built("Tool\n  .new(1)", line: 2)
  end

  def test_a_name_of_the_app_or_of_a_written_constant_says_nothing
    assert_equal "untyped", built("Box.new(1)")
    assert_equal "untyped", built("Kit::Box.new(1)")
    assert_equal "untyped", built("Tool.new(1)", more: { "script" => "class Kit::Tool < Box\nend" })
    ["Tool = pick(Box)", "Kit::Tool ||= pick(Box)", "Tool, rest = pick(Box)", "Object.const_set(name, Box)", "go(:Tool, Box)", "go(\"Tool\", Box)", "go(%w[Tool Part], Box)", "def self.const_missing(_) = Box",
     "include ActiveSupport::Deprecation::DeprecatedConstantAccessor"].each do |text|
      assert_equal "untyped", built("Tool.new(1)", more: { "b.rb" => text }), text
    end
  end

  def test_each_constant_on_the_line_has_to_be_such_a_one
    assert_equal "untyped", built("Tool.new(Box.new(1))")
    assert_equal "untyped", built("Tool.new(box::Part.new(1))")
    refute_equal "untyped", built("Tool.new(Part.new(1))")
  end

  def test_another_call_stays_as_it_is
    assert_equal "::Integer", built("Tool.new(1)", receiver_type: "::Integer")
    assert_equal "untyped", built("Tool.new(1)", receiver: "send")
    assert_equal "untyped", built("Tool.new(1)", kind: "typed")
  end
end
