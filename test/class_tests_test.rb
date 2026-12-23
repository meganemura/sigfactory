# frozen_string_literal: true

require "test_helper"

# Which defs test a value with no type for a class that an object of another
# class passes for.
class ClassTestsTest < Minitest::Test
  Call = Sigfactory::Parameters::Call

  def held?(body, type: nil, given: [], stand_ins: [], others: {})
    text = "def ask(v, w)\n  #{body}\nend\n"
    tests = Sigfactory::ClassTests.new({ "a.rb" => text, **others }, stand_ins, ->(name) { given.include?(name) })
    names = %w[is_a? kind_of? instance_of? === nil?]
    calls = type ? names.map { |name| Call.new(path: "a.rb", line: 2, name:, kind: "typed", receiver: "v", receiver_type: type, reached: [], arguments: [["v", type]], keywords: {}, spread: nil) } : []
    !tests.scan(text, calls).defs.empty?
  end

  def test_a_test_that_another_class_passes
    [
      "v.is_a?(Time)", "v.is_a?(::Time)", "v.kind_of?(Numeric)", "v.instance_of?(Float)", "Time === v", "case v when Time then v end",
      "case v when String, Time then v end", "v => Time", "v in { at: Time }", "case v\n  in [Time => at] then at\n  end", "v.is_a?(ActiveSupport::NumericWithFormat)"
    ].each { assert held?(_1), _1 }
  end

  def test_a_test_that_only_its_own_class_passes
    ["v.is_a?(String)", "Integer === v", "case v when Integer then v end", "case v in { at: Integer } then v end", "is_a?(Time)", "v.is_a?(kind)", "Time.now", "v == Time"].each { refute held?(_1), _1 }
  end

  def test_a_value_the_checker_typed
    refute held?("v.is_a?(Time)", type: "::String | ::Time")
    refute held?("Time === v", type: "::Time?")
    refute held?("v.nil? ? v : 1", type: "::String?")
    assert held?("v.is_a?(Time)", type: "::Array[untyped]")
    assert held?("v.is_a?(Time)", type: "untyped")
  end

  def test_a_constant_that_a_text_gives_the_class
    assert held?("v.is_a?(Moment)", others: { "b.rb" => "Moment = ::Time" })
    assert held?("v.is_a?(Later)", others: { "b.rb" => "Moment = Time\nLater ||= Moment" })
    refute held?("v.is_a?(Moment)", others: { "b.rb" => "Moment = String" })
  end

  def test_a_class_of_the_app_that_answers_for_itself
    assert held?("v.is_a?(String)", given: [:is_a?])
    refute held?("String === v", given: [:is_a?])
    assert held?("String === v", given: [:===])
    assert held?("v.is_a?(String)", stand_ins: ["Rake::FileList"], others: { "b.rb" => "Rake::FileList[\"*\"]" })
    refute held?("v.is_a?(String)", stand_ins: ["Rake::FileList"])
    refute held?("v.is_a?(String)", stand_ins: ["ActiveSupport::Duration"], others: { "b.rb" => "ActiveSupport::Duration.build(1)" })
  end

  def test_a_value_read_where_nil_said_yes
    [
      "v.nil? ? v : 1", "return v if v.nil?", "return 1 unless v.nil?\n  v", "!v.nil? ? 1 : v", "v.nil? && v", "!v.nil? || v", "(w || v.nil?) && 1\n  v.nil? ? [v] : 1",
      "if w && v.nil? then [v] end", "unless w || !v.nil? then v end", "if !v.nil?\n  return 1\nend\nv", "while v.nil?\n  v\nend", "@a.nil? ? @a : 1"
    ].each { assert held?(_1), _1 }
    [
      "v.nil? ? 1 : v", "return 1 if v.nil?\n  v", "v.nil? || v.empty?", "!v.nil? && v", "v unless v.nil?", "v.nil?", "[v.nil?, v]", "if w || v.nil? then v end",
      "if v.nil? then w end\n  v", "v.nil? ? v.nil? : 1", "nil? ? self : 1"
    ].each { refute held?(_1), _1 }
  end
end
