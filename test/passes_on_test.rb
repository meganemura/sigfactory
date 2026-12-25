# frozen_string_literal: true

require "test_helper"
require "sigfactory/booted/passes_on"

# Which bodies of method_missing hand a name on to the one behind them. Each
# answer is held to what Ruby gives when the body runs.
class PassesOnTest < Minitest::Test
  NAMES = %w[to_str to_path to_ary].freeze
  ROLES = "def method_missing(name, *args, &block)\n  if name.to_s.match(/^is_(\\w+)_of[?]$/) || name.to_s.match(/^is_(\\w+)[?]$/)\n    first = args.first\n    return first\n  end if Roles.shortcuts\n  super\nend"

  HANDED = [
    ROLES,
    "def method_missing(name, *) = super",
    "def method_missing(name, ...)\n  return super unless name.end_with?(\"?\")\n  7\nend",
    "def method_missing(name, *args)\n  if name.start_with?(\"is_\", \"has_\") then 7\n  else super\n  end\nend",
    "def method_missing(name, *args)\n  return super if !name.to_s.end_with?(\"?\")\n  7\nend",
    "def method_missing(name, *args)\n  unless /\\Ais_/ =~ name\n    super\n  else\n    7\n  end\nend",
    "def method_missing(name, *args)\n  return super if Roles.shortcuts\n  super\nend",
    "def method_missing(name, *args)\n  return 7 if name == :admin? && args.any? { |one| one }\n  super\nend",
    "def method_missing(name, *args)\n  return 7 if name == \"to_str\"\n  super\nend",
    "def method_missing(name, *args)\n  (name == :admin?) ? 7 : super\nend"
  ].freeze

  KEPT = [
    "def method_missing(name, *args)\n  7\nend",
    "def method_missing(name, *args)\n  return 7 if name.to_s.match(/_/)\n  super\nend",
    "def method_missing(name, *args)\n  return 7 if name == :to_str\n  super\nend",
    "def method_missing(name, *args)\n  return 7 if name.to_s == \"to_path\"\n  super\nend",
    "def method_missing(name, *args)\n  return 7 if name.match?(/TO_ARY/i)\n  super\nend",
    "def method_missing(name, *args)\n  return 7 unless name.end_with?(\"?\")\n  super\nend",
    "def method_missing(name, *args)\n  return 7 if Roles.shortcuts\n  super\nend",
    "def method_missing(name, *args)\n  return 7 if name == :admin? || Roles.shortcuts\n  super\nend",
    "def method_missing(name, *args)\n  name = :other\n  super\nend",
    "def method_missing(name, *args)\n  super(:other)\nend",
    "def method_missing(name, *args)\n  super()\nend",
    "def method_missing(name, *args)\n  super\n  7\nend",
    "def method_missing(name, *args)\n  super.to_s\nend",
    "def method_missing(name, *args)\n  super\nrescue NoMethodError\n  7\nend",
    "def method_missing(name, *args)\n  return 7 if name.to_s.match(/#{"\#{Roles.shortcuts}"}/)\n  super\nend",
    "def method_missing(name, *args)\n  return 7 if name.to_s.sub(\"to_\", \"is_\").match(/^is_/)\n  super\nend",
    "def method_missing(name, *args)\n  return 7 if ROLES.include?(name)\n  super\nend",
    "def method_missing(name, *args)\n  super if name.end_with?(\"?\")\nend",
    "def method_missing(*args)\n  super\nend",
    "def method_missing(name, kept = (return 7))\n  super\nend",
    "def method_missing(name, *args)\n  super { 7 }\nend",
    "def self.method_missing(name, *args)\n  super\nend"
  ].freeze

  def all?(text, line = 1) = Sigfactory::PassesOn.all?(text, line, NAMES)

  def test_a_body_that_answers_other_names_hands_these_on
    HANDED.each { |text| assert all?(text), text }
  end

  def test_a_body_that_may_answer_one_of_them_does_not
    KEPT.each { |text| refute all?(text), text }
    refute all?("def method_missing(name, *)", 1)
    refute all?("#{HANDED[1]}\n", 2)
    refute all?("def method_missing(name, *) = super; def method_missing(name, *) = 7")
  end

  # Ruby finds no conversion through a body that hands the names on.
  def test_ruby_finds_no_conversion_there
    HANDED.each do |text|
      [true, false].each do |shortcuts|
        roles = Module.new
        roles.const_set(:Roles, Module.new { define_singleton_method(:shortcuts) { shortcuts } })
        kind = roles.module_eval("Class.new { #{text}\n def respond_to_missing?(*) = false }", __FILE__, __LINE__)
        NAMES.each { |name| assert_raises(NoMethodError, text) { kind.new.public_send(name) } }
        assert_raises(TypeError, text) { "" + kind.new }
      end
    end
  end
end
