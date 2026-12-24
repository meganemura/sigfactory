# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require "set"
require_relative "diagnosis"
require_relative "reader_tests"

module Sigfactory
  # Finds the refusals of a nil that a test cannot read, since the instance
  # variable was written before, as the class's `setup` does for each test:
  #
  #     class OrderTest < ActiveSupport::TestCase
  #       def setup
  #         @order = Order.new
  #       end
  #
  #       test("a total") { @order.total }
  #     end
  #
  # The checker does not know that `setup` runs first, so it takes nil among
  # what `@order` gives.
  #
  # `written` gives the text with a local of the same length in place of each
  # such read, `_order`, which the opening line of the test sets to the
  # variable without nil. No read moves. The checker then says what is left
  # of its refusals, so a method that an Order lacks stays refused.
  #
  # `setup` counts where it is a def in the body of the class or a call there
  # with a block, and writes the variable in a statement of its own that
  # nothing before it can skip. Rails runs the blocks one after another and
  # passes over the rest where one throws `:abort`, so the caller says whether
  # a text of the tests may do that. A read counts in
  # a `test` block or a `test_` def of that body, and in a block there only of a
  # call that is known to run it on the test. The caller names the variables
  # that no write gives nil.
  #
  # So a variable that holds a value once holds one from then on. A read counts
  # too behind a write in the same body (`@dir = Dir.mktmpdir` and then
  # `File.join(@dir, "a")` in `setup` itself), and where a test of the variable
  # leads to it (`Process.kill("TERM", @child) if @child`).
  #
  # `teardown` reads what `setup` wrote. It also runs after a `setup` that
  # raised, with the variable still nil: that test has failed by then, and says
  # so, so a finding there would ask for nothing more.
  #
  # It is pure: a text and the diagnostics in. It knows Prism and nothing of
  # Steep, files, or Rails.
  class SetUp
    # The test's own calls that run their block on the test itself.
    KEEPS = %i[
      assert_changes assert_difference assert_emails assert_enqueued_emails assert_enqueued_jobs assert_enqueued_with assert_no_changes
      assert_no_difference assert_no_emails assert_no_enqueued_emails assert_no_enqueued_jobs assert_no_performed_jobs assert_no_queries
      assert_nothing_raised assert_output assert_performed_jobs assert_performed_with assert_queries_count assert_raise assert_raises
      assert_silent capture_io freeze_time perform_enqueued_jobs travel travel_to
    ].to_set.freeze #: Set[Symbol]

    # What Minitest adds to every object, whose block it only yields to:
    # `Time.stub(:now, noon) { @order.total }`. A constant's alone counts.
    STUB = :stub #: Symbol

    # The library's classes whose `setup` runs before each test.
    CASES = %w[
      ActiveSupport::TestCase ActiveJob::TestCase ActionCable::TestCase ActionCable::Channel::TestCase ActionCable::Connection::TestCase
      ActionController::TestCase ActionDispatch::IntegrationTest ActionDispatch::SystemTestCase ActionMailbox::TestCase ActionMailer::TestCase
      ActionView::TestCase Rails::Generators::TestCase
    ].freeze #: Array[String]

    # What a text may do so that `setup` does not run first, or that the
    # variable is gone: a `test` or a `setup` of its own, a callback skipped.
    UNSETTLED = /\bremove_instance_variable\b|\bskip_callback\b|\bdef (?:self\.)?test\b|\bdef self\.setup\b|\b(?:define_\w*method|alias\w*|undef\w*|remove_method)\b.*\b(?:test|setup)\b(?!_)/ #: Regexp

    # One test: where its text opens, and the reads in it.
    Test = Data.define(
      :node, #: Prism::Node
      :at, #: Integer
      :reads #: Array[Prism::InstanceVariableReadNode]
    )

    # Whether the texts leave the order of `setup` and the tests to the
    # library, and the calls of KEEPS too.
    # @rbs texts: Array[String]
    #: (Array[String]) -> bool
    def self.settled?(texts)
      named = /\bdef (?:self\.)?(?:#{Regexp.union([*KEEPS, STUB].map(&:to_s)).source})(?![\w?!=])/
      texts.none? { UNSETTLED.match?(_1) || named.match?(_1) }
    end

    # Whether a text may hold such a test.
    # @rbs text: String
    #: (String) -> bool
    def self.may?(text) = text.match?(/@\w+\s*=/)

    # @rbs @text: String
    # @rbs @tests: Array[Test]
    # @rbs @blocks: bool

    # known says, by a class and the name of a variable of it, whether no
    # write gives it nil, and that the class is a test class which the texts
    # name nowhere else.
    # @rbs text: String
    # @rbs known: ^(String, String) -> bool
    # @rbs blocks: bool -- whether each block given to `setup` runs before the tests
    #: (String, ^(String, String) -> bool, ?blocks: bool) -> void
    def initialize(text, known, blocks: true)
      @text = text
      @blocks = blocks
      @tests = [] #: Array[Test]
      each_class(Prism.parse(text).value, []) { |name, body| @tests.concat(tests(name, body, known)) }
    end

    # The text the checker is to read, or nil where it holds no such read.
    #: () -> String?
    def written
      return if @tests.empty?

      bytes = @text.b
      # Each read keeps its length, so the texts of the tests go in after.
      @tests.each { |test| test.reads.each { bytes[_1.location.start_offset, 1] = "_" } }
      @tests.sort_by { -_1.at }.each do |test|
        names = test.reads.map { _1.name.to_s }.uniq.sort
        bytes.insert(test.at, " #{names.map { "#{local(_1)} = (#{_1} || raise)" }.join("; ")}".b)
      end
      bytes.force_encoding(@text.encoding)
    end

    # The refusals of a nil that the checker takes back once it reads that
    # text: before holds what it said of the file, and after of the text. A
    # test with a refusal that only the text has keeps all of its own: the
    # checker gives a refused call no type, so in `@order.customer.nmae` the
    # nil may be all it speaks of.
    # @rbs before: Array[Diagnostic]
    # @rbs after: Array[Diagnostic]
    #: (Array[Diagnostic], Array[Diagnostic]) -> Array[Diagnostic]
    def gone(before, after)
      known = before.to_set { [_1.line, _1.column, _1.id] }
      left = after.to_set { [_1.line, _1.column, _1.id] }
      @tests.flat_map do |test|
        lines = test.node.location.start_line..test.node.location.end_line
        next [] if after.any? { lines.cover?(_1.line) && _1.line != lines.begin && !known.include?([_1.line, _1.column, _1.id]) }

        before.select { lines.cover?(_1.line) && ReaderTests.nil?(_1) && !left.include?([_1.line, _1.column, _1.id]) }
      end
    end

    private

    #: (String) -> String
    def local(name) = name.sub("@", "_")

    # Each class that a body of the file opens with its name, with that body.
    # @rbs node: Prism::Node
    # @rbs nesting: Array[String]
    # @rbs &block: (String, Array[Prism::Node]) -> void
    #: (Prism::Node, Array[String]) { (String, Array[Prism::Node]) -> void } -> void
    def each_class(node, nesting, &block)
      statements =
        case node
        when Prism::ProgramNode then node.statements.body
        when Prism::ClassNode, Prism::ModuleNode
          nesting = [*nesting, node.constant_path.slice.delete_prefix("::")]
          body = node.body
          body.is_a?(Prism::StatementsNode) ? body.body : []
        else []
        end #: Array[Prism::Node]
      yield nesting.join("::"), statements if node.is_a?(Prism::ClassNode)
      statements.each { each_class(_1, nesting, &block) }
    end

    # The tests of a class that read what its `setup` writes.
    # @rbs name: String
    # @rbs body: Array[Prism::Node]
    # @rbs known: ^(String, String) -> bool
    #: (String, Array[Prism::Node], ^(String, String) -> bool) -> Array[Test]
    def tests(name, body, known)
      # A module ahead of the class may have a `setup` of its own.
      return [] if body.any? { _1.is_a?(Prism::CallNode) && _1.name == :prepend }

      written = body.flat_map { first_writes(_1) }.uniq
      valued = {} #: Hash[Symbol, bool]
      body.filter_map do |node|
        inside = test_body(node) || around_body(node) or next
        at = open_end(node) or next
        found = [] #: Array[Prism::InstanceVariableReadNode]
        reads(inside, named?(node, :setup) ? [] : written, found)
        found.select! { |read| valued.fetch(read.name) { valued[read.name] = known.call(name, read.name.to_s) } }
        taken = found.any? { |one| inside.slice.match?(/(?<![\w@])#{local(one.name.to_s)}(?!\w)/) }
        Test.new(node: node, at: at, reads: found) unless found.empty? || taken
      end
    end

    # The variables that `setup` writes before the test, whatever it does.
    # @rbs node: Prism::Node
    #: (Prism::Node) -> Array[Symbol]
    def first_writes(node)
      body =
        case node
        when Prism::DefNode then node.body if node.name == :setup && node.receiver.nil? && node.parameters.nil?
        when Prism::CallNode
          block = node.block
          block.body if @blocks && node.name == :setup && node.receiver.nil? && node.arguments.nil? && block.is_a?(Prism::BlockNode) && block.parameters.nil?
        end
      return [] unless body.is_a?(Prism::StatementsNode)

      body.body.take_while { !leaves?(_1) }.filter_map { _1.name if _1.is_a?(Prism::InstanceVariableWriteNode) }
    end

    # Whether a statement may end the body it is in with no error.
    # @rbs node: Prism::Node
    #: (Prism::Node) -> bool
    def leaves?(node)
      [Prism::ReturnNode, Prism::NextNode, Prism::BreakNode].include?(node.class) || (node.is_a?(Prism::CallNode) && node.name == :throw) || node.compact_child_nodes.any? { leaves?(_1) }
    end

    # What a test runs: the body of a `test` block or of a `test_` def.
    # @rbs node: Prism::Node
    #: (Prism::Node) -> Prism::Node?
    def test_body(node)
      case node
      when Prism::DefNode then node.body if node.name.start_with?("test_") && node.receiver.nil? && node.parameters.nil?
      when Prism::CallNode
        block = node.block
        block.body if node.name == :test && node.receiver.nil? && block.is_a?(Prism::BlockNode) && block.parameters.nil?
      end
    end

    # What runs before or after a test on the test itself: the body of a
    # `setup` or a `teardown`, as a def or as a block.
    # @rbs node: Prism::Node
    #: (Prism::Node) -> Prism::Node?
    def around_body(node)
      return unless named?(node, :setup) || named?(node, :teardown)

      case node
      when Prism::DefNode then node.body if node.parameters.nil?
      when Prism::CallNode
        block = node.block
        block.body if block.is_a?(Prism::BlockNode) && block.parameters.nil?
      end
    end

    # @rbs node: Prism::Node
    # @rbs name: Symbol
    #: (Prism::Node, Symbol) -> bool
    def named?(node, name) = (node.is_a?(Prism::DefNode) || node.is_a?(Prism::CallNode)) && node.name == name && node.receiver.nil?

    # The place at the end of the line that a test opens on, where nothing
    # but the opening is on it.
    # @rbs node: Prism::Node
    #: (Prism::Node) -> Integer?
    def open_end(node)
      at = if node.is_a?(Prism::DefNode) then (node.rparen_loc || node.name_loc).end_offset if node.end_keyword_loc
           elsif node.is_a?(Prism::CallNode) && node.block.is_a?(Prism::BlockNode) then node.block.opening_loc.end_offset
           end
      at if at && @text.byteslice(at..).to_s.match?(/\A[ \t]*\r?\n/)
    end

    # Whether the block of a call runs on the test, before the call returns.
    # @rbs node: Prism::CallNode
    #: (Prism::CallNode) -> bool
    def keeps?(node)
      receiver = node.receiver
      receiver.nil? ? KEEPS.include?(node.name) : node.name == STUB && (receiver.is_a?(Prism::ConstantReadNode) || receiver.is_a?(Prism::ConstantPathNode))
    end

    # The reads that run on the test and that a value reaches: held names the
    # variables that hold one when the node starts.
    # @rbs node: Prism::Node
    # @rbs held: Array[Symbol]
    # @rbs found: Array[Prism::InstanceVariableReadNode]
    #: (Prism::Node, Array[Symbol], Array[Prism::InstanceVariableReadNode]) -> void
    def reads(node, held, found)
      case node
      when Prism::InstanceVariableReadNode then found << node if held.include?(node.name)
      when Prism::DefNode, Prism::ClassNode, Prism::ModuleNode, Prism::SingletonClassNode, Prism::EmbeddedVariableNode, Prism::LambdaNode then return
      when Prism::StatementsNode
        node.body.each do |one|
          reads(one, held, found)
          held |= [one.name] if one.is_a?(Prism::InstanceVariableWriteNode)
        end
        return
      when Prism::IfNode
        reads(node.predicate, held, found)
        node.statements&.then { reads(_1, held | shown(node.predicate), found) }
        node.subsequent&.then { reads(_1, held, found) }
        return
      when Prism::AndNode
        reads(node.left, held, found)
        reads(node.right, held | shown(node.left), found)
        return
      when Prism::CallNode
        block = node.block
        node.compact_child_nodes.each { reads(_1, held, found) unless _1.equal?(block) && block.is_a?(Prism::BlockNode) && !keeps?(node) }
        return
      end
      node.compact_child_nodes.each { reads(_1, held, found) }
    end

    # The variables that hold a value where the condition is true.
    # @rbs node: Prism::Node
    #: (Prism::Node) -> Array[Symbol]
    def shown(node)
      case node
      when Prism::InstanceVariableReadNode then [node.name]
      when Prism::AndNode then shown(node.left) | shown(node.right)
      when Prism::ParenthesesNode
        body = node.body
        body.is_a?(Prism::StatementsNode) && body.body.one? ? shown(body.body.first || raise) : []
      else []
      end
    end
  end
end
