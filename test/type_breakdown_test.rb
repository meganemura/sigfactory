# frozen_string_literal: true

require_relative "test_helper"

# The counts themselves are held by verification/targets/declaration_coverage_test.rb.
class TypeBreakdownTest < Minitest::Test
  def measure(ruby, *signatures) = Sigfactory::TypeBreakdown.new("app/a.rb" => ruby).measure(signatures)

  RUBY = <<~RUBY
    class Till
      attr_reader :total, :note
      attr_writer :limit
      def initialize(total) = @total = total
      def ring(coupon) = coupon.percent
      def close = nil
      alias shut close
    end
  RUBY

  def test_each_kind_is_said_apart
    report = measure(RUBY, <<~RBS)
      class Till
        @total: ::Integer
        interface _Needs_ring
          def percent: (?) -> untyped
        end
        def total: () -> ::Integer
        def initialize: (::Integer total) -> void
        def ring: (_Needs_ring coupon) -> untyped
        def close: () -> void
      end
    RBS
    counts = Sigfactory::TypeBreakdown.to_h(report)

    assert_equal({ "class_or_value" => 3, "interface" => 1, "void" => 2, "untyped" => 5, "total" => 11, "untyped_with_hint" => 0 }, counts.except("results", "parameters", "instance_variables"))
    counts.each_value { |row| assert_equal row["total"], row.except("total", "untyped_with_hint").values.sum if row.is_a?(Hash) }
    assert_equal "types of 11 places: 3 class or value, 1 interface, 2 void, 5 untyped; calls on an untyped value are not checked (sigfactory untyped lists why it has no type)",
                 Sigfactory::TypeBreakdown.line(report)
  end

  # `interface | untyped` holds no call to anything, so it is untyped to every
  # count, and only the words beside it say that the signature names something.
  def test_a_demand_that_some_runs_make_is_untyped_with_a_hint
    report = measure(RUBY, <<~RBS)
      class Till
        @total: _May_need_round | untyped
        @note: untyped?
        attr_reader total: untyped
        interface _May_need_round
          def round: (?) -> untyped
        end
        def initialize: ((_May_need_round | untyped) total) -> void
        def ring: ((_May_need_round | untyped)? coupon) -> (untyped | _May_need_round)
        def close: () -> untyped?
      end
    RBS
    counts = Sigfactory::TypeBreakdown.to_h(report)

    assert_equal({ "class_or_value" => 0, "interface" => 0, "void" => 1, "untyped" => 10, "total" => 11, "untyped_with_hint" => 4 }, counts.except("results", "parameters", "instance_variables"))
    assert_equal [1, 2, 1], %w[results parameters instance_variables].map { counts.dig(_1, "untyped_with_hint") }
    assert_includes Sigfactory::TypeBreakdown.line(report), "1 void, 10 untyped (4 with a hint); calls on"
    assert_includes Sigfactory::TypeBreakdown.table(report), "  parameters: 0 class or value, 0 interface, 0 void, 3 untyped (2 with a hint)\n"
  end

  def test_a_type_goes_ahead_of_a_hint
    signatures = ["class Till\n  @total: _May_need_round | untyped\nend\n", "class Till\n  attr_reader total: ::Integer\nend\n"]
    [signatures, signatures.reverse].each do |texts|
      report = measure("class Till; def initialize(total) = @total = total; end", *texts)
      assert_equal [1, 0], report[:ivars].values_at(:typed, :hinted)
    end
    overloads = measure("class A; def f(x) = x; end", "class A\n  def f: (untyped x) -> (_May_need_round | untyped) | (untyped x) -> ::Integer\nend\n")
    assert_equal [1, 0], overloads[:results].values_at(:typed, :hinted)
  end

  # A person writes a reader as `attr_reader` where sigfactory writes a def.
  def test_attributes_and_aliases_of_a_hand_written_signature_count
    written = <<~RBS
      class Till
        attr_reader total: ::Integer
        attr_reader note (): ::String
        attr_writer limit: ::Integer
        def initialize: (::Integer total) -> void
        def ring: (::Coupon coupon) -> ::Integer
        def close: () -> void
        alias shut close
      end
    RBS
    report = measure(RUBY, written)

    assert_equal 0, Sigfactory::TypeBreakdown.to_h(report)["untyped"], report.inspect
    refute_includes Sigfactory::TypeBreakdown.line(report), "not checked"
    assert_equal 1, measure("class A; def a = @b = 1; end", "class A\n  attr_reader b (): ::Integer\nend").dig(:total, :total) - measure("class A; def a = 1; end", "class A\nend").dig(:total, :total)
    assert_equal 0, measure("class A; def a = @b = 1; end", "class A\n  attr_reader b (): ::Integer\nend").dig(:ivars, :typed)
  end

  def test_nothing_is_said_where_nothing_is_counted
    assert_nil Sigfactory::TypeBreakdown.line(measure("LIMIT = 1", "class A\nend"))
    assert_nil Sigfactory::TypeBreakdown.line(measure(RUBY))
    assert_match(/\ATypes: N\/A \(no results/, Sigfactory::TypeBreakdown.table(measure("LIMIT = 1", "class A\nend")))
    assert_equal({ "reason" => "no generated RBS" }, Sigfactory::TypeBreakdown.to_h(measure(RUBY)))
  end

  GEM = {
    "till.gemspec" => "Gem::Specification.new { |s| s.name = \"till\"; s.version = \"0.1\"; s.files = [] }\n",
    "Steepfile" => "target :lib do\n  signature \"sig\"\n  check \"lib\"\nend\n",
    "config/sigfactory.rb" => "Sigfactory.infer_types = true\n",
    "lib/till.rb" => "class Till\n  def limit = 3\n  def ring(coupon) = coupon\nend\n",
    "lib/desk.rb" => "class Desk\n  def open = true\nend\n"
  }.freeze

  # The commands say one set of numbers, and `check` says them where it has
  # nothing else to say.
  def test_the_commands_end_with_the_line
    Dir.mktmpdir do |dir|
      GEM.each { |path, text| FileUtils.mkdir_p(File.dirname(File.join(dir, path))) && File.write(File.join(dir, path), text) }
      status, _, err = Shop.sigfactory(dir, "rbs", types: true)
      assert_equal 0, status, err
      line = err[/^sigfactory: types of 4 places: .*\n/]
      assert line, err

      assert_equal [0, "", "0 diagnostics\n#{line}"], Shop.sigfactory(dir, "check", types: true)
      assert_equal [0, "", ""], Shop.sigfactory(dir, "check", "--json", types: true)
      assert_includes Shop.sigfactory(dir, "check", "lib/desk.rb", types: true).last, "sigfactory: types of 1 place: 1 class or value, 0 interface, 0 void, 0 untyped\n"

      _, text, = Shop.sigfactory(dir, "stats")
      _, json, = Shop.sigfactory(dir, "stats", "--json")
      types = JSON.parse(json).fetch("types")
      said = line[/places: ([^;\n]*)/, 1]
      assert_equal said, Sigfactory::TypeBreakdown.words(types.slice("class_or_value", "interface", "void", "untyped"))
      assert text.start_with?("Types: #{said} (4 places)\n  results: "), text
    end
  end
end
