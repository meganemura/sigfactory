# frozen_string_literal: true

require "test_helper"

# With scarp's --every-overload a check asks Steep nothing. What is wrong
# whichever overload runs has to stay then: a misspelled name in the list of a
# splat, a block that is wrong for one member of a union, and two uses of one
# value that no overload makes right together. What one makes right has to go.
class EveryOverloadTest < Minitest::Test
  RUBY = <<~RUBY
    class Desk
      def splat(desk, order) = desk.deliver("hello", *order.nmaes)
      def deeper(desk, order) = desk.deliver("hello", *order.names.frist(2))
      def argument(desk, order) = desk.deliver("hello", *order.names.first("two"))
      def block(desk, order) = desk.deliver("hello", *order.names.map { |one| one.upcsae })
      def overloaded(desk, order) = desk.both(*order.nmaes)
      def right(desk, order) = desk.deliver("hello", *order.names)
      def first_only(desk, order) = desk.each_part(order.code) { |part| part + 1 }
      def second_only(desk, order) = desk.each_part(order.code) { |part| part.upcase }
      def guarded(desk, order) = order.note ? desk.clean(order.note).upcase : ""
      def either_block(desk, order) = desk.held(order.code == 1 ? "s" : nil) { it.upcase }
      def either_name(desk, order) = desk.held(order.code == 1 ? "s" : nil, &:upcase)
      def wrong_block(desk, order) = desk.held(order.code == 1 ? "s" : nil) { it + 1 }
      def handed_on(desk, order) = desk.deliver(desk.clean(order.note))
      def among(desk, order) = /re/.match?(%w[red blue].find { |one| one == order.any })
      def two_uses(desk, order) = desk.each_part(order.any) { |part| part.upcase; part.abs }
      def result(desk, order) = desk.each_part(order.any) { |part| part.upcase }.abs
      def one_use(desk, order) = desk.each_part(order.any) { |part| part.upcase }.upcase
      def float(desk, order) = (3 + order.any).then { |sum| puts sum.nan?; puts sum.pred }
      def float_alone(desk, order) = (3 + order.any).then { |sum| puts sum.nan? }
      def branches(desk, order) = (code = desk.part(order.any); order.note ? code.upcase : code.abs)
    end
  RUBY
  SIGNATURES = <<~RBS
    class Order
      def names: () -> Array[String]
      def code: () -> (Integer | String)
      def note: () -> String?
      def any: () -> untyped
    end
    class Desk
      def deliver: (String, ?String, ?String) -> String
      def both: (Integer, Integer) -> Integer | (String, String) -> String
      def each_part: (Integer) { (Integer) -> untyped } -> Integer | (String) { (String) -> untyped } -> String
      def part: (Integer) -> Integer | (String) -> String
      def held: (String) { (String) -> untyped } -> Integer | (nil) { (String) -> untyped } -> nil
      def clean: (String) -> String | (nil) -> nil
  RBS
  KEPT = ["2 NoMethod", "3 NoMethod", "4 ArgumentTypeMismatch", "5 NoMethod", "6 NoMethod", "8 UnresolvedOverloading", "9 UnresolvedOverloading", "13 UnresolvedOverloading", "16 NoMethod", "17 NoMethod", "19 NoMethod"].freeze

  def setup
    skip "only scarp's project asks Steep" unless Sigfactory::ScarpProject.available?

    @weighs = Sigfactory::ScarpProject.every_overload_supported?
    skip "this scarp does not weigh the overloads" unless @weighs
  end

  def teardown = (weigh(@weighs) unless @weighs.nil?)

  def weigh(value) = Sigfactory::ScarpProject.instance_variable_set(:@every_overload_supported, value)

  def refused(dir) = Sigfactory::ScarpProject.new(dir).diagnostics.map { |row, _| "#{row.line} #{row.id.delete_prefix("Ruby::")}" }.uniq

  def test_what_steep_keeps_stays_and_what_it_leaves_out_goes
    Dir.mktmpdir do |dir|
      defs = RUBY.scan(/def (\w+)/).flatten.map { |name| "  def #{name}: (Desk, Order) -> untyped\n" }.join
      { "Steepfile" => "target :app do\n  signature \"sig\"\n  check \"app\"\nend\n", "app/desk.rb" => RUBY,
        "sig/desk.rbs" => "#{SIGNATURES}#{defs}end\n" }.each { |path, text| Probe.write(dir, path, text) }
      assert_equal KEPT, refused(dir)
      weigh(false)
      # Steep names the call around the misspelled list too, and does not
      # follow the value of the block to line 18.
      assert_equal (KEPT + ["6 UnresolvedOverloading", "18 NoMethod"]).sort, refused(dir).sort
    end
  end
end
