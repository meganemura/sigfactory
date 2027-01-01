# frozen_string_literal: true

require "test_helper"
require_relative "probes/overload-uses/diagnostics"

# Keep the original location and wording even when another overload
# moves a refusal from the call to an operation inside its block.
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
  KEPT = ["2 NoMethod", "3 NoMethod", "4 ArgumentTypeMismatch", "5 NoMethod", "6 NoMethod",
          "16 NoMethod", "17 NoMethod", "19 NoMethod"].freeze
  CALLS = ["8 UnresolvedOverloading", "9 UnresolvedOverloading", "13 UnresolvedOverloading"].freeze

  def refused(dir, mode, direct: false)
    before = ENV["SIGFACTORY_SCARP_OVERLOADS"]
    ENV["SIGFACTORY_SCARP_OVERLOADS"] = mode
    project = Sigfactory::ScarpProject.new(dir)
    rounds = []
    project.define_singleton_method(:check_text) do |changed, args|
      rounds << args if args.include?("--every-overload")
      super(changed, args)
    end
    rows = project.diagnostics.map { |row, _| [row.line, row.column, row.id, row.message] }
    if direct && mode == "1" && ENV["SCARP_EXECUTABLE"].to_s.empty?
      assert_equal 1, rounds.length
      assert_includes rounds.first, Dir.children(File.join(dir, "app")).map { "app/#{_1}" }.first
      refute_includes rounds.first, "--results"
    else
      assert_empty rounds
    end
    rows
  ensure
    ENV["SIGFACTORY_SCARP_OVERLOADS"] = before
  end

  def test_direct_calls_with_and_without_an_answer
    skip "requires scarp" unless Sigfactory::ScarpProject.available?

    Dir.mktmpdir do |dir|
      Probe.write(dir, "Steepfile", Probe::STEEPFILE)
      Probe.write(dir, "app/box.rb", "class Box\n  def a(d,x) = d.part(x).upcase\n  def b(d,x) = d.part(x).tyop\nend\n")
      Probe.write(dir, "sig/box.rbs", <<~RBS)
        class Box
          def part: (Integer) -> Integer | (String) -> String
          def a: (Box, untyped) -> untyped
          def b: (Box, untyped) -> untyped
        end
      RBS
      original = refused(dir, nil)
      assert_equal [3], original.map(&:first)
      assert_equal original, refused(dir, "1", direct: true)
    end
  end

  def test_a_second_use_or_a_later_write_can_rule_out_an_overload
    skip "requires scarp" unless Sigfactory::ScarpProject.available?

    Dir.mktmpdir do |dir|
      bodies = OverloadUses::BODIES
      methods = bodies.each_with_index.map { |body, i| "  def f#{i}(d, x) = (#{body})\n" }.join
      signatures = bodies.each_index.map { |i| "  def f#{i}: (Box, untyped) -> untyped\n" }.join
      Probe.write(dir, "Steepfile", Probe::STEEPFILE)
      Probe.write(dir, "app/box.rb", "class Box\n#{methods}end\n")
      Probe.write(dir, "sig/box.rbs", <<~RBS)
        class Box
          def part: (Integer) -> Integer | (String) -> String
          def run: (Integer) { (Integer) -> untyped } -> Integer | (String) { (String) -> untyped } -> String
        #{signatures}end
      RBS
      original = refused(dir, nil)
      loop_line = bodies.index { _1.include?("[1, 2].each") } or raise
      assert original.any? { |line, _, code, _| line == loop_line + 2 && code == "Ruby::NoMethod" }
      assert_equal original, refused(dir, "1")
    end
  end

  def test_what_steep_keeps_stays_and_what_it_leaves_out_goes
    Dir.mktmpdir do |dir|
      defs = RUBY.scan(/def (\w+)/).flatten.map { |name| "  def #{name}: (Desk, Order) -> untyped\n" }.join
      { "Steepfile" => "target :app do\n  signature \"sig\"\n  check \"app\"\nend\n", "app/desk.rb" => RUBY,
        "sig/desk.rbs" => "#{SIGNATURES}#{defs}end\n" }.each { |path, text| Probe.write(dir, path, text) }
      skip "requires scarp" unless Sigfactory::ScarpProject.available?

      original = refused(dir, nil)
      kept = original.map { |line, _, id, _| "#{line} #{id.delete_prefix("Ruby::")}" }.uniq
      assert_equal (KEPT + CALLS + ["6 UnresolvedOverloading", "18 NoMethod"]).sort, kept.sort
      assert_equal original, refused(dir, "1")
    end
  end
end
