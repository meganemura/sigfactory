# frozen_string_literal: true

require "test_helper"

# The checker types `Array(value)` of an untyped value as the empty list and
# refuses every call on an element. Each refusal that goes has one beside it
# that stays.
class WrappedListsTest < Minitest::Test
  # Each call, with whether it stays refused.
  CALLS = {
    "Array(given).map(&:to_i)" => false,
    "Array(given).map { |one| one.to_s }" => false,
    "Array(given).map { it.to_s }" => false,
    "Array(given).map { _1.to_s }" => false,
    "Array(given).each_with_index { |one, index| one.to_s * index }" => false,
    "Array(given).each_with_index { |one, index| one.to_s; index.upcase }" => true,
    "Array(given).compact.uniq.map { |one| one.to_s }" => false,
    "Array(given).map.with_index { |one, index| one.to_s * index }" => true,
    "Array(given).any? { |one| one > 1 && one.even? }" => false,
    "Array(given[:hosts] || given[:host]).map { |one| one.to_s.strip.downcase }" => false,
    "Array(given).each { |one| given << 1 if given.size == 1; one.upcase }" => true,
    "Array(given).drop(given.replace([1]).size - 1).each { |one| one.upcase }" => true,
    "Array(given).select { break [1] }.each { |one| one.upcase }" => true,
    "Array(given).each { |one| binding.local_variable_set(:one, 1); one.upcase }" => true,
    "Array(given).each { |one| 1.times { one = 1 }; one.upcase }" => true,
    "Array(given).group_by(&:kind)" => false,
    "Array(given).fill(1).each { |one| one.upcase }" => true,
    "Array(given).replace([1]).each { |one| one.upcase }" => true,
    "Array(given).map! { 1 }.each { |one| one.upcase }" => true,
    "Array(given).inject { |one, two| one.upcase; 1 }" => true,
    "ids = Array(given); ids.replace([1]); ids.each { |one| one.upcase }" => true,
    "most = Array(given); most[0] = 1; most.each(&:upcase)" => true,
    "held = Array(given); held.each { |one| one.to_i }" => true,
    "list = Array(given); list = Array(nil) if given; list.map(&:to_i)" => true,
    "Array(nil).map { |one| one.to_i }" => true,
    "Array(order).map { |one| one.nmae }" => true,
    "Array(order).map(&:nmae)" => true,
    "[order].map(&:nmae)" => true,
    "Array(given).nmae" => true,
    "Array(given).map { |one| order.nmae }" => true,
    "none = nil; Array(given).map { |one| none&.nmae }" => true,
    "raise(\"stop\").nmae" => true,
    "Array(given).map(&:to_i).each { |one| Array(nil).each { |one| one.nmae } }" => true
  }.freeze

  LISTS = <<~RUBY
    class Lists
      def run(given)
        order = Order.first!
    #{CALLS.keys.map { "    #{_1}\n" }.join}  end
    end
  RUBY

  def test_an_element_of_a_wrapped_list_is_refused_nothing
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      File.write(File.join(dir, "app/models/lists.rb"), LISTS)
      _, out, err = Shop.sigfactory(dir, "check", "--no-baseline", "app/models/lists.rb")

      first = LISTS.lines.index { _1.include?("order = Order") } + 2
      refused = out.lines.filter_map { Integer($1) if _1 =~ /\Aapp\/models\/lists\.rb:(\d+):/ }.uniq
      found = CALLS.keys.each_with_index.to_h { |call, index| [call, refused.include?(first + index)] }
      assert_equal CALLS, found, out + err
    end
  end

  def element?(code, message = "Type `bot` does not have method `to_s`", argument: "untyped", reached: "::Kernel#Array", at: code.index("to_s"), texts: {})
    call = Sigfactory::Parameters::Call.new(path: "a.rb", line: 1, name: "Array", kind: "typed", receiver: nil, receiver_type: nil, reached: [reached],
                                            arguments: [["lvar", argument]], keywords: {}, spread: nil)
    diagnostic = Sigfactory::Diagnostic.new(path: "a.rb", line: 1, column: at, severity: "error", id: "Ruby::NoMethod", message: message,
                                            model: nil, kind: nil, name: nil, suggestion: nil, nil_read: nil)
    Sigfactory::WrappedLists.new([call], texts) { code }.element?(diagnostic)
  end

  def test_only_an_element_that_the_text_shows_counts
    assert element?("Array(x).each { |one| one.to_s }")
    assert element?("owner = 1; Array(x).map { |one| { id: owner.id, name: one.to_s } }")
    assert element?("Array(x).compact.each_slice(2) { |(one, two)| one.to_s }")
    refute element?("Array(x).each { |one| one.to_s }", argument: "nil")
    refute element?("Array(x).each { |one| one.to_s }", reached: "::Lists#Array")
    refute element?("Array(x).each { |one| one.to_s }", "Type `::Integer` does not have method `to_s`")
    ["Array(x).each { |one| one = nil; one.to_s }", "Array(x).each { |one| one&.to_i; none.to_s }", "Array(x).each { |one = nil| one.to_s }", "Array(x).each { |one; two| two.to_s }",
     "Array(x).each { ->(one) { one.to_s } }", "Array(x).each { one = nil; one.to_s }", "one = nil; Array(x).each { one.to_s }", "list = Array(x); list << 1; list += [nil]; list.each { |one| one.to_s }",
     "def a(list) = (list = Array(x); list.each { |one| one.to_s })", "Array(x).each { def b(one) = one.to_s }", "self.Array(x).each { |one| one.to_s }", "[Array(x)].each { |one| one.to_s }",
     "list = Array(x); list.each { |one| one.to_s }", "Array(x).tap { _1.fill(1) }.each { |one| one.to_s }", "Array(x).zip(y).each { |one| one.to_s }", "Array(x).each_with_object([]) { |one, two| two.to_s }", "Array(x).each { |one| LISTS.clear; one.to_s }", "Array(x).each { |one| @list.clear; one.to_s }", "Array(x).each { |one| change; one.to_s }",
     "Array(x).sort_by { rand }.each { |one| one.to_s }", "Array(x).each { |one| one.each { list.clear }; one.to_s }", "Array(x).each { |one| one.name = 1; one.to_s }",
     "owner = 1; Array(x).each { |one| owner.add(1); one.to_s }", "owner = 1; Array(x).each { |one| owner.pop; one.to_s }", "owner = 1; Array(x).each { |one| owner.fill!; one.to_s }",
     "Array(x).each { 1 }.each { |one| one.to_s }"].each { |code| refute element?(code), code }
  end

  # A macro as Action Text's has_rich_text: its calls say each name it makes.
  MACRO = <<~'RUBY'
    module Marks
      def marks(name, strict: strict_by_default)
        class_eval <<-CODE, __FILE__, __LINE__ + 1
          def #{name}
            text_#{name}
          end
        CODE
      end
    end
  RUBY

  def test_a_method_of_a_list_that_the_app_replaces_gives_any_value
    code = "Array(x).compact.each { |one| one.to_s }"
    ["class Array\n  def compact = [1]\nend", "module Enumerable\n  def each = 1\nend", "Array.define_method(:each) { 1 }", "Array.prepend(Module.new { def compact = [1] })", "def ones(list) = list.define_singleton_method(:each) { 1 }",
     "module Kernel\n  def Array(value) = [1]\nend", "refine(Array) do\n  def compact = [1]\nend", "module Ones\n  def each = 1\nend",
     "def Ones.change(name = :each) = define_method(name) { 1 }", "#{MACRO}Array.extend(Marks)\nArray.marks(:each)"].each { |text| refute element?(code, texts: { "a.rb" => text }), text }
    ["def Ones.change(code) = class_eval(code)", "def Ones.change = define_method(\"to\" + \"tal\") { 1 }", "class Basket\n  def total = 1\nend", "class Array\n  def second = self[1]\nend", "#{MACRO}class Page\n  extend Marks\n  marks :body\nend"].each { |text| assert element?(code, texts: { "a.rb" => text }), text }
  end
end
