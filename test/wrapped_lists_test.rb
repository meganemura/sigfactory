# frozen_string_literal: true

require "test_helper"

# The checker types `Array(value)` of an untyped value as the empty list and
# refuses every call on an element. Each refusal that goes has one beside it
# that stays.
class WrappedListsTest < Minitest::Test
  # The text that the rounds read keeps every line and column, and a reason
  # says the call as the app wrote it.
  def test_the_lists_of_the_rounds
    lists = Sigfactory::WrappedLists
    {
      "Order.find(Array(given))" => "Order.find([*    given])",
      "orders.find(Array(given[:a] || given[:b])).map(&:to_i)" => "orders.find([*    given[:a] || given[:b]]).map(&:to_i)",
      "Order.find Array(Array(given[0]))" => "Order.find [*    Array(given[0])]",
      "Order.find(Array(\n  given\n))" => "Order.find([*    \n  given\n])",
      "Order.find(Array((given if a)))" => "Order.find([*    (given if a)])",
      "Order.find(Array(\"あ\" + given))" => "Order.find([*    \"あ\" + given])"
    }.each do |source, written|
      assert_equal(written, lists.in_place(source, Set[1]))
      assert_equal(source, lists.unwritten(written))
    end
    ["Array(given)", "Order.find(Array(*given))", "Order.find(Array(a: 1))", "Order.find(Array())", "Order.find(Box.Array(given))", "find(Array(given))", "Order.find(Array(given).first)", "Order.find(Array(given), 1)",
     "Order.find(Array(given)) { _1 }", "Order.find(Array(given), &one)", "Order.find(*Array(given))", "Order.find(a: Array(given))", "Order.where(Array(given))"].each { assert_equal(_1, lists.in_place(_1, Set[1])) }
    assert_equal("a.find(Array(given))\na.find([*    given])", lists.in_place("a.find(Array(given))\na.find(Array(given))", Set[2]))
  end

  def test_the_lines_of_untyped_lists
    call = ->(line, type, **given) { Sigfactory::Parameters::Call.new(path: "a.rb", line:, name: "Array", kind: "typed", receiver: nil, receiver_type: "self", reached: ["::Kernel#Array"], arguments: [["send", type]], keywords: {}, spread: nil).with(**given) }
    found = ->(*calls) { Sigfactory::WrappedLists.untyped(calls) }
    assert_equal({ "a.rb" => Set[1, 2] }, found.(call.(1, "untyped"), call.(2, "untyped"), call.(3, "::String")))
    assert_empty found.(call.(1, "untyped"), call.(1, "::String"))
    assert_empty found.(call.(1, "untyped", reached: ["::Shop#Array"]))
    assert_empty found.(call.(1, "untyped", receiver: "const"))
  end

  # Each call, with whether it stays refused.
  CALLS = {
    "Array(given).map(&:to_i)" => false,
    "Array(given).map { |one| one.to_s }" => false,
    "Array(given).map { it.to_s }" => false,
    "Array(given).map { _1.to_s }" => false,
    "Array(given).each_with_index { |one, index| one.to_s * index }" => false,
    "Array(given).each_with_index { |one, index| one.to_s; index.upcase }" => true,
    "Array(given).compact.uniq.map { |one| one.to_s }" => false,
    "Array(given).map.with_index { |one, index| one.to_s * index }" => false,
    "Array(given).any? { |one| one > 1 && one.even? }" => false,
    "Array(given[:hosts] || given[:host]).map { |one| one.to_s.strip.downcase }" => false,
    "Array(given).each { |one| given << 1 if given.size == 1; one.upcase }" => false,
    "Array(given).drop(given.replace([1]).size - 1).each { |one| one.upcase }" => false,
    "Array(given).select { break [1] }.each { |one| one.upcase }" => true,
    "Array(given).each { |one| binding.local_variable_set(:one, 1); one.upcase }" => false,
    "Array(given).each { |one| 1.times { one = 1 }; one.upcase }" => false,
    "Array(given).group_by(&:kind)" => false,
    "Array(given).fill(1).each { |one| one.upcase }" => false,
    "Array(given).replace([1]).each { |one| one.upcase }" => false,
    "Array(given).map! { 1 }.each { |one| one.upcase }" => false,
    "Array(given).inject { |one, two| one.upcase; 1 }" => false,
    "ids = Array(given); ids.replace([1]); ids.each { |one| one.upcase }" => false,
    "most = Array(given); most[0] = 1; most.each(&:upcase)" => false,
    "held = Array(given); held.each { |one| one.to_i }" => false,
    "list = Array(given); list = Array(nil) if given; list.map(&:to_i)" => true,
    "ids = Array(given); ids << \"a\"; ids.push(1).concat([2])" => false,
    "ids = Array(given); ids.include?(1) || ids.index(1)" => false,
    "ids = Array(given) + [1]; ids.each { |one| one.to_s }" => false,
    "ids = Array(given); puts ids.join(\",\"), ids.first" => false,
    "ids = Array(given); ids = [1] if ids.empty?; ids.sum { |one| one.to_i }" => false,
    "ids, rest = Array(given); ids.to_s + rest.to_s" => false,
    "ids = Array(given); ids.each_slice(2).to_h { |one, two| [one.to_s, two] }" => false,
    "ids = Array(given); ids.frist" => true,
    "ids = Array(given); ids.first(1).map { |one| one.to_i.upcase }" => true,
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

  def lists(text, argument: "untyped", reached: "::Kernel#Array", lines: [1])
    calls = lines.map do |line|
      Sigfactory::Parameters::Call.new(path: "a.rb", line:, name: "Array", kind: "typed", receiver: nil, receiver_type: nil, reached: [reached],
                                       arguments: [["lvar", argument]], keywords: {}, spread: nil)
    end
    Sigfactory::WrappedLists.new(text, calls)
  end

  def test_the_written_list_is_the_same_in_ruby
    { "Array(x)" => "[*(x)]", "puts Array(x), 1" => "puts [*(x)], 1", "Array(Array(x).first)" => "[*([*(x)].first)]", "Array(\n  x\n)" => "[*(\n  x\n)]", "é = Array(x); Array(x)" => "é = [*(x)]; [*(x)]" }.each do |text, written|
      assert_equal written, lists(text).written
      [nil, 1, "a", [], [nil], [1, 2], { a: 1 }, 1..3].each { |x| assert_equal eval("(#{text})", binding, __FILE__, __LINE__), eval("(#{written})", binding, __FILE__, __LINE__) } unless text.start_with?("puts")
    end
    assert_nil lists("Array(x)", argument: "nil").written
    assert_nil lists("Array(x)", reached: "::Lists#Array").written
    ["Array x", "self.Array(x)", "Array.new(x)", "Array(&x)"].each { assert_nil lists(_1).written, _1 }
    assert_nil lists("\nArray(x)").written
  end

  def test_a_refusal_is_gone_where_the_written_text_has_none
    at = lambda do |column, message = "Type `bot` does not have method `to_s`"|
      Sigfactory::Diagnostic.new(path: "a.rb", line: 1, column:, severity: "error", id: "Ruby::NoMethod", message:, model: nil, kind: nil, name: nil, suggestion: nil, nil_read: nil)
    end
    text = "Array(x).each { |one| one.to_s }; raise.to_s"
    first, last = at.(text.index("to_s")), at.(text.rindex("to_s"))
    other = at.(3, "Type `::Order` does not have method `nmae`")
    list = lists(text)
    assert_equal [first], list.gone([first, last, other], [at.(list.written.rindex("to_s"))])
    assert_equal [first, last], list.gone([first, last, other], [])
  end
end
