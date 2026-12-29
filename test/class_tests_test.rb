# frozen_string_literal: true

require "test_helper"

# Which defs test a value with no type for a class that an object of another
# class passes for.
class ClassTestsTest < Minitest::Test
  Call = Sigfactory::Parameters::Call

  def held?(body, type: nil, given: [], stand_ins: ["ActiveSupport::Duration"], others: {}, takes: "v, w")
    text = "def ask(#{takes})\n  #{body}\nend\n"
    tests = Sigfactory::ClassTests.new({ "a.rb" => text, **others }, stand_ins, ->(name) { given.include?(name) })
    names = %w[is_a? kind_of? instance_of? === nil?]
    calls = type ? names.map { |name| Call.new(path: "a.rb", line: 2, name:, kind: "typed", receiver: "v", receiver_type: type, reached: [], arguments: [["v", type]], keywords: {}, spread: nil) } : []
    !tests.scan(text, calls).defs.empty?
  end

  def test_only_a_relative_path_can_start_with_an_inherited_name
    others = { "types.rb" => "module Types; module File; class Stat; end; end; end" }
    ["v.is_a?(T)", "v.instance_of?((T))", "T === v", "case v when T then v end", "v in T"].each do |guard|
      assert held?(guard.sub("T", "File::Stat"), others:), guard
      assert held?(guard.sub("T", "File::Nested::Stat"), others:), guard
      refute held?(guard.sub("T", "::File::Stat"), others:), guard
      refute held?(guard.sub("T", "Other::Stat"), others:), guard
    end
  end

  def test_grouped_components_of_relative_paths
    others = { "types.rb" => "module Types; module File; class Stat; end; end; end" }
    ["v.is_a?(T)", "v.kind_of?(T)", "v.instance_of?(T)", "T === v", "case v when T then v end"].each do |guard|
      ["(File)::Stat", "((File))::Stat", "((File)::Nested)::Stat", "(nil; File)::Stat"].each do |path|
        assert held?(guard.sub("T", path), others:), path
        refute held?(guard.sub("T", path.sub("File", "::File")), others:), path
      end
    end
  end

  def test_parenthesized_names_keep_their_scope
    others = { "types.rb" => "module Types; class String; end; end" }
    ["v.is_a?(T)", "v.kind_of?(T)", "v.instance_of?(T)", "T === v", "case v when T then v end"].each do |guard|
      ["(String)", "((String))", "(nil; String)"].each do |name|
        assert held?(guard.sub("T", name), others:), guard
        refute held?(guard.sub("T", name.sub("String", "::String")), others:), guard
      end
    end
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

  # Both answer for themselves, and the checker reads the signatures alone.
  def test_a_value_typed_as_one_that_answers_for_itself
    assert held?("v.is_a?(Time)", type: "::ActiveSupport::TimeWithZone")
    assert held?("Time === v", type: "(::ActiveSupport::TimeWithZone | nil)")
    refute held?("v.nil? ? v : 1", type: "::ActiveSupport::TimeWithZone")
    ["v.is_a?(Integer)", "v.kind_of?(Comparable)", "v.instance_of?(Float)", "v.is_a?(Priced)"].each { assert held?(_1, type: "(::ActiveSupport::Duration | nil)"), _1 }
    ["v.is_a?(ActiveSupport::Duration)", "Integer === v", "case v when Integer then v end", "v.nil? ? v : 1"].each { refute held?(_1, type: "::ActiveSupport::Duration"), _1 }
  end

  def test_a_bare_name_in_a_when_may_be_a_different_class
    ["String = Integer", "String ||= Integer", "Q::String = Integer", "const_set(:String, Integer)", 'Q.const_set("String", ::Integer)'].each do |change|
      other = { "b.rb" => change }
      assert held?("case v when String then v end", others: other, stand_ins: [])
      refute held?("case v when ::String then v end", others: other, stand_ins: [])
      refute held?("case v when Symbol then v end", others: other, stand_ins: [])
    end
  end

  def test_a_class_question_can_read_a_different_constant
    changes = ["module Tones; String = Integer; end", "class Q; const_set(:String, Integer); end",
               'Q.const_set("String", Integer)', "Q.send(:const_set, :String, Integer)", "Q::String = Integer"]
    changes.product(%w[is_a? kind_of? instance_of?]).each do |change, question|
      other = { "b.rb" => change }
      assert held?("v.#{question}(String)", others: other, stand_ins: [])
      refute held?("v.#{question}(::String)", others: other, stand_ins: [])
      refute held?("v.#{question}(Symbol)", others: other, stand_ins: [])
    end
  end

  def test_nested_declarations_can_supply_a_bare_class_name
    changes = ["module Types; class String; end; end", "class Types::String; end", "module Types::String; end"]
    tests = ["v.is_a?(String)", "case v when String then v end", "String === v", "v in String"]
    changes.product(tests).each do |change, body|
      other = { "b.rb" => change }
      assert held?(body, others: other, stand_ins: []), [change, body]
      refute held?(body.sub("String", "::String"), others: other, stand_ins: [])
      refute held?(body, others: { "b.rb" => "class String; end" }, stand_ins: [])
      refute held?(body, others: { "b.rb" => "module Types; class ::String; end; end" }, stand_ins: [])
    end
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
      "v.nil? ? v : 1", "v.nil? ? { v: } : 1", "return v if v.nil?", "return 1 unless v.nil?\n  v", "!v.nil? ? 1 : v", "v.nil? && v", "!v.nil? || v", "(w || v.nil?) && 1\n  v.nil? ? [v] : 1",
      "if w && v.nil? then [v] end", "unless w || !v.nil? then v end", "if !v.nil?\n  return 1\nend\nv", "while v.nil?\n  v\nend", "@a.nil? ? @a : 1",
      "if v.nil?\n  1\nelse\n  raise w\nend\nv", "w.each do\n  if v.nil? then 1 else next end\n  v\nend"
    ].each { assert held?(_1), _1 }
    [
      "v.nil? ? 1 : v", "return 1 if v.nil?\n  v", "v.nil? || v.empty?", "!v.nil? && v", "v unless v.nil?", "v.nil?", "[v.nil?, v]", "if w || v.nil? then v end",
      "if v.nil? then w end\n  v", "v.nil? ? v.nil? : 1", "nil? ? self : 1",
      "if v.nil?\n  nil\nelsif v == w\n  v\nelse\n  raise w\nend", "if v.nil? then 1 else return v end"
    ].each { refute held?(_1), _1 }
    refute held?("if v.nil?\n  nil\nelse\n  raise w\nend", takes: "v")
    assert held?("if v.nil?\n  nil\nelse\n  raise w\nend", takes: "v, w = v")
  end

  def test_a_mock_that_is_not_told_its_class
    ["mock = Minitest::Mock.new\nmock.expect(:go, true)", "use(Minitest::Mock.new)", "Minitest::Mock.new().expect :go, 1"].each { refute held?("v.is_a?(String)", others: { "b.rb" => _1 }), _1 }
    ["mock = Minitest::Mock.new(\"a\")", "mock = Minitest::Mock.new \"a\"", "mock = Minitest::Mock.new\nmock.expect(:is_a?, true, [String])", "mock = Minitest::Mock.new\nmock.expect(name, true)", "Class.new(Minitest::Mock)"].each do
      assert held?("v.is_a?(String)", others: { "b.rb" => _1 }), _1
    end
  end

  def test_a_project_with_no_active_support
    refute held?("v.is_a?(Integer)", stand_ins: [])
    assert held?("v.is_a?(Integer)", stand_ins: [], others: { "b.gemspec" => "s.add_dependency \"activesupport\"" })
  end

  # `class Card < BasicObject` with a method_missing of its own.
  def test_a_typed_value_whose_class_may_answer_for_itself
    bare = { "b.rb" => "class Card < BasicObject\nend" }
    assert held?("v.is_a?(String)", type: "::Card", others: bare)
    refute held?("v.is_a?(String)", type: "::String | ::Card", others: bare)
    refute held?("v.is_a?(String)", type: "::Card")
  end
end
