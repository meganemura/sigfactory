# frozen_string_literal: true

require "test_helper"

# The signature of Ruby's `rand` gives a nil for any range, and only an empty
# one gives it. Each refusal that goes has one beside it that stays.
class RangedRandTest < Minitest::Test
  # Each call, with whether it stays refused.
  CALLS = {
    "rand(1..6).times { given }" => false,
    "rand(1...6).times { given }" => false,
    "rand((1..6)).succ" => false,
    "Kernel.rand(-3..-1).abs" => false,
    "rand(0.5..1.5).round" => false,
    "[1, 2].first(rand(0..2))" => false,
    "1 + rand(1..6)" => false,
    "count = rand(1..6); count.times { given }" => false,
    "most = rand(1..6); [1, 2].first(most)" => false,
    "each = rand(1..6); [1].each { each.succ }" => false,
    "rand(6..1).succ" => true,
    "rand(1...1).succ" => true,
    "rand(1..given.to_i).succ" => true,
    "rand(1..).succ" => true,
    "rand(1..6).nmae" => true,
    "[1, 2].take(\"\#{rand(1..6)}\")" => true,
    "one = rand(1..6); one = nil if given; one.succ" => true,
    "two = rand(1..6); [1].each { two = nil }; two.succ" => true,
    "six = rand(1..6) if given; six.succ" => true,
    "[rand(1..6)].last.succ" => true
  }.freeze

  # A def in which the nil hid another mistake keeps both refusals.
  HIDDEN = ["rand(1..6).fdiv(\"2\")", "rand(1..6).succ.nmae", "more = rand(1..6).succ; more.nmae"].freeze

  DICE = <<~RUBY
    class Dice
      def run(given)
    #{CALLS.keys.map { "    #{_1}\n" }.join}  end
    #{HIDDEN.each_with_index.map { |call, index| "  def hidden#{index} = (#{call})\n" }.join}end
  RUBY

  def refused(dir, first)
    _, out, err = Shop.sigfactory(dir, "check", "--no-baseline", "app/models/dice.rb")
    lines = out.lines.filter_map { Integer($1) if _1 =~ /\Aapp\/models\/dice\.rb:(\d+):/ }.uniq
    HIDDEN.each_index { |index| assert_includes lines, first + CALLS.size + 1 + index, out + err }
    [CALLS.keys.each_with_index.to_h { |call, index| [call, lines.include?(first + index)] }, out + err]
  end

  def test_a_range_with_a_number_in_it_gives_no_nil
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      File.write(File.join(dir, "app/models/dice.rb"), DICE)
      found, said = refused(dir, 3)
      assert_equal CALLS, found, said

      # An app that may put another method in its place keeps every refusal.
      FileUtils.mkdir_p(File.join(dir, "test/support"))
      ["Kernel.define_method(:rand) { |*| nil }", "def Dice.change = define_method(\"ra\" + \"nd\") { |*| nil }", "def Dice.change(code) = class_eval(code)"].each do |text|
        File.write(File.join(dir, "test/support/dice.rb"), "#{text}\n")
        found, said = refused(dir, 3)
        assert_empty found.reject { |_, kept| kept }, "#{text}\n#{said}"
      end
    end
  end

  def test_what_may_replace_the_method
    ["def rand(range) = nil", "stub(:rand)", "eval(\"def rand = 1\")", "alias rand pick", "alias_method \"rand\", :pick", "class_eval(\"alias_method :rand, :pick\")", "instance_eval(\"def self.rand(*) = nil\")"].each { |text| assert Sigfactory::RangedRand.replaced?(text), text }
    ["rand(1..6)", "# rand", "order(\"RAND()\")", "Random.rand(3)", "say \"calls rand twice\""].each { |text| refute Sigfactory::RangedRand.replaced?(text), text }
  end

  def test_every_line_and_column_stays
    call = Sigfactory::Parameters::Call.new(path: "a.rb", line: 1, name: "rand", kind: "typed", receiver: nil, receiver_type: nil, reached: ["::Kernel#rand"],
                                            arguments: [], keywords: {}, spread: nil)
    written = ->(text, calls = [call]) { Sigfactory::RangedRand.new(text, calls).written }
    assert_equal "é = rand(1    ) + rand(0       )", written.("é = rand(1..60) + rand(0.5..1.0)")
    assert_nil written.("rand(6..1)")
    assert_nil written.("rand(1..6)", [])
    assert_nil written.("rand(1..6)", [call.with(reached: ["::Dice#rand"])])
  end

  # `rand` as the key of a hash names no method.
  def test_a_key_puts_no_other_method_in_place
    refute Sigfactory::RangedRand.replaced?("raise if params[:rand] != session[\"rand\"]\n")
    assert Sigfactory::RangedRand.replaced?("names[0] = :rand\n")
    assert Sigfactory::RangedRand.replaced?("send(:define_method, :rand) { 1 }\n")
  end
end
