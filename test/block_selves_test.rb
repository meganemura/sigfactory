# frozen_string_literal: true

require "test_helper"
require "sigfactory/doubts/block_selves"
require "sigfactory/parameters"
require "hegel"

# Which values of a block stand on a self that the method given the block
# may have changed, as Workspace asks it each round.
class BlockSelvesTest < Minitest::Test
  include Hegel::Syntax::Methods

  OTHER = <<~RUBY
    class Other
      def fine = yield
      def called(&run) = run&.call
      def on(&run) = fine(&run)
      def bare(&) = fine(&)
      def around(&run) = fine { run.call }
      def itself_again(&run) = run ? itself_again(&run) : 1
      def kept(&run) = @run = run
      def turned(&run) = instance_exec(&run)
      def dots(...) = fine(...)
      def above(&run) = super
      def given(&run) = [run]
      def by_kept(&run) = kept(&run)
    end
  RUBY
  KEEPERS = %w[fine called on bare around itself_again].freeze
  TURNERS = %w[kept turned dots above given by_kept].freeze

  # A call as the checker gives it: on a method of Other where it is one.
  def call(name, line, path = "a.rb")
    own = (KEEPERS + TURNERS + ["sold"]).include?(name)
    Sigfactory::Parameters::Call.new(path:, line:, name:, kind: own || name == "each" ? "typed" : "untyped", receiver: "send", receiver_type: own ? "::Other" : "untyped",
                                     reached: own ? ["::Other##{name}"] : (name == "each" ? ["::Array#each"] : []), arguments: [], keywords: {}, spread: nil)
  end

  def inner
    OTHER.lines.each_with_index.flat_map { |line, at| (KEEPERS + ["kept"]).filter_map { |name| call(name, at + 1, "other.rb") if line.split("=", 2).last.include?(name) } }
  end

  # The helpers of a test yield to their block, and a gem's stub calls it.
  # One that a text defines, or on another object, is any method.
  def test_a_helper_of_a_test
    held = lambda do |name, others: {}, **given|
      text = "def to\n  x = 1\n  #{name} { x = zed }\n  x\nend\n"
      found = Sigfactory::Parameters::Call.new(path: "a.rb", line: 3, name:, kind: "typed", receiver: nil, receiver_type: nil, reached: ["::Helper##{name}"], arguments: [], keywords: {}, spread: nil).with(**given)
      BlockSelves.new({ "a.rb" => text }, others, ->(_) { false }).affected([found]).first.any?
    end
    %w[assert_enqueued_with assert_difference travel_to].each { |name| refute held.(name), name }
    refute held.("assert_raises", reached: [], kind: "untyped")
    assert held.("assert_raises", receiver: "send")
    assert held.("assert_raises", others: { "b.rb" => "def assert_raises(&run) = instance_exec(&run)\n" })
    refute held.("stub", receiver: "const", reached: ["::Object#stub"])
    assert held.("stub", receiver: "const", reached: ["::Shop#stub"])
  end

  # RSpec runs the body of a group on the group's class, and a note tells the
  # checkers so. A block in it that is not one of a group is asked for itself.
  def test_the_body_of_an_example_group
    text = "RSpec.describe Order do\n  context \"new\" do\n    before { go(user) }\n  end\nend\n"
    group = ->(line) { Sigfactory::Specs.name("spec/a_spec.rb", line) }
    known = Set[group.(1), group.(2)]
    calls = [[1, "describe", ["::RSpec.describe"]], [2, "context", ["::#{group.(1)}.context"]], [3, "before", ["::#{group.(2)}.before"]]].map { |line, name, reached| call(name, line, "spec/a_spec.rb").with(kind: "typed", reached:) }
    held = lambda do |groups: known, others: {}, typed: ["::#{group.(2)}.before"], source: text|
      BlockSelves.new({ "spec/a_spec.rb" => source }, others, ->(method) { typed.include?(method) }, groups:).affected(calls).last.to_a
    end

    assert_empty held.call
    assert_equal [["spec/a_spec.rb", 3]], held.call(groups: Set.new)
    assert_equal [["spec/a_spec.rb", 3]], held.call(groups: Set[group.(1)])
    assert_equal [["spec/a_spec.rb", 3]], held.call(typed: [])
    # A project's own `context` may run the block on anything.
    assert_equal [["spec/a_spec.rb", 3]], held.call(others: { "b.rb" => "def context(*, &run) = other.instance_exec(&run)\n" })
    assert_empty held.call(others: { "b.rb" => "def context(name) = name\n" })
    assert_equal [["spec/a_spec.rb", 3]], held.call(source: text.sub("context", "around"))
  end

  # The defs and the lines held for a def with the body, whose block the
  # method gets on line 3.
  def held(body, name, typed = ["::Array#each"])
    text = "def to\n  x = 1\n#{body}\n  x\nend\n"
    BlockSelves.new({ "a.rb" => text, "other.rb" => OTHER }, {}, ->(method) { typed.include?(method) }).affected([call(name, 3), *inner]).then { |defs, lines| [defs.keys, lines.to_a] }
  end
  BlockSelves = Sigfactory::BlockSelves

  def test_a_method_that_only_yields_calls_or_hands_on_keeps_the_self
    KEEPERS.each { assert_equal([[], []], held("  it.#{_1} { x = zed }", _1), _1) }
    TURNERS.each { assert_equal([["a.rb", 1]], held("  it.#{_1} { x = zed }", _1).first, _1) }
  end

  def test_a_method_no_text_defines_keeps_it_where_a_signature_says_so_or_by_its_name
    assert_equal([[], []], held("  it.each { x = zed }", "each"))
    assert_equal([[], []], held("  it.each { x = zed }", "each", []))
    assert_equal([[], []], held("  it.sold { x = zed }", "sold", ["::Other#sold"]))
    assert_equal([["a.rb", 1]], held("  it.other { x = zed }", "other").first)
    assert_equal([[], []], held("  it.map { x = zed }", "map"))
  end

  # Action Controller keeps the block of a format that `respond_to` names
  # and calls it as it is. Each condition of that is taken away in turn.
  def test_the_arm_of_a_respond_to
    arm = lambda do |name: "html", text: nil, others: {}, reached: ["::AbstractController::Collector##{name}"], responds: [Sigfactory::FormatArms::MIME_RESPONDS], displaced: ->(_) { false }|
      text ||= "def to\n  respond_to do |format|\n    format.#{name} { Shop.sell(zed) }\n  end\nend\n"
      made = ->(called, line, to) { call("each", line).with(name: called, reached: to) }
      BlockSelves.new({ "a.rb" => text }, others, ->(method) { method == Sigfactory::FormatArms::MIME_RESPONDS })
        .affected([made.("respond_to", 2, responds), made.(name, 3, reached)], displaced:).last.to_a
    end
    on = [["a.rb", 3]]
    assert_empty arm.()
    assert_empty arm.(name: "json")
    assert_equal on, arm.(displaced: nil)
    assert_equal on, arm.(displaced: ->(name) { name == :html })
    assert_equal on, arm.(others: { "b.rb" => "class Box\n  def html(&run) = instance_exec(&run)\nend\n" })
    assert_equal on, arm.(name: "any")
    assert_equal on, arm.(name: "instance_exec")
    assert_equal on, arm.(reached: ["::Shop#html"])
    assert_equal on, arm.(reached: [])
    assert_equal on, arm.(responds: ["::Shop#respond_to"])
    lines = ->(inside, parameters = "|format|") { arm.(text: "def to(other)\n  respond_to do #{parameters}\n    #{inside}\n  end\nend\n") }
    assert_empty lines.("format.html { Shop.sell(zed) } if other")
    assert_empty lines.("other.each { format.html { Shop.sell(zed) } }")
    assert_equal on, lines.("other.html { Shop.sell(zed) }")
    assert_equal on, lines.("format = other; format.html { Shop.sell(zed) }")
    assert_equal on, lines.("other.each { |format| format.html { Shop.sell(zed) } }")
    assert_equal on, lines.("format.html { Shop.sell(zed) }", "|format, other|")
    # What a block inside the arm runs on is asked for itself.
    assert_equal on, lines.("format.html { |html| html.phone { Shop.sell(zed) } }")
  end

  def test_each_way_out_of_the_block
    ["x = zed", "x = self", "x = @a", "x = self.zed", "x ||= zed", "x, y = zed, 1", "return zed", "break zed", "y = zed; x = y", "x = [zed]", "x = zed if b", "[1].map { x = zed }", "x = super()"].each do |inside|
      assert_equal([["a.rb", 1]], held("  it.kept { #{inside} }", "kept").first, inside)
    end
    ["x = 2", "y = zed", "zed", "x = A.b", "x = \"\#{zed}\"", "|z| x = z", "x = 1 if zed", "def y = @a"].each do |inside|
      assert_equal([[], []], held("  it.kept { #{inside} }", "kept"), inside)
    end
  end

  def test_the_lines_that_carry_the_value
    assert_equal([[], [["a.rb", 3]]], held("  it.kept { @y = zed }", "kept"))
    assert_equal([[], [["a.rb", 3]]], held("  it.kept { Shop.sell(zed) }", "kept"))
    assert_equal([[["a.rb", 1]], [["a.rb", 4]]], held("  it.kept { x = zed }\n  Shop.sell(x)", "kept"))
    assert_equal([[], []], held("  it.kept { Shop.sell(1) }", "kept"))
  end

  # Whatever chain of keepers a block goes down, one turner at its end
  # holds the value, and none leaves it.
  def test_a_chain_of_methods
    Hegel.test do |tc|
      links = tc.draw(integers(min_value: 1, max_value: 6))
      turned = tc.draw(booleans)
      defs = (1..links).map { |n| "  def m#{n}(&run) = #{(n == links) ? (turned ? "instance_exec(&run)" : "run.call") : "m#{n + 1}(&run)"}\n" }
      other = "class Chain\n#{defs.join}end\n"
      made = ->(name, line, path) { call("each", line, path).with(name:, receiver_type: "::Chain", reached: ["::Chain##{name}"]) }
      calls = [made.("m1", 3, "a.rb"), *(1...links).map { made.("m#{_1 + 1}", _1 + 1, "c.rb") }]
      found = BlockSelves.new({ "a.rb" => "def to\n  x = 1\n  it.m1 { x = zed }\n  x\nend\n", "c.rb" => other }, {}, ->(_) { false }).affected(calls)
      assert_equal(turned, found.first.any?)
    end
  end
end
