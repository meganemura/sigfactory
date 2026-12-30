# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require_relative "../filtered_lists"

module Sigfactory
  # The path of a Tempfile that still has its file:
  #
  #     file = Tempfile.new("report")
  #     file.write(text)
  #     File.size(file.path)
  #
  # The signature gives a String or nil, since a Tempfile has no path once its
  # file is deleted. `edits` writes `(file.path||::Kernel.raise)` in place of
  # each read of the path of a local that holds a new Tempfile and nothing
  # else, and the checker says what is left of its refusals (LiteralShapes),
  # so a misspelled call stays refused.
  #
  # The code in front of the read may only call the local's own methods, none
  # of which deletes the file, or hand it to a few of Ruby's own. Where a loop
  # or a block may run a deletion ahead of the read, the finding stays.
  #
  # It is pure: a tree in, the places of its text and what to write there out.
  # It knows Prism and nothing of Steep or files.
  class TempPaths
    CALLED = /\bTempfile\b/ #: Regexp

    CLASSES = %w[Tempfile ::Tempfile].freeze #: Array[String]

    # What a Tempfile may be asked with its file still there after: its own
    # methods and those of the File it stands for. `close` counts without an
    # argument alone.
    KEEPS = %i[
      write print puts printf << putc syswrite binmode rewind flush fsync close closed? path size length read gets getc each_line each_char readlines readline readpartial
      seek pos pos= tell truncate eof? eof chmod set_encoding external_encoding fileno sync sync= open flock stat mtime
    ].freeze #: Array[Symbol]

    # The classes of Ruby's own that write to a file, or read it.
    HANDS = %w[IO ::IO FileUtils ::FileUtils].freeze #: Array[String]
    COPIES = %i[copy_stream cp copy compare_file cmp].freeze #: Array[Symbol]

    REPEATS = [Prism::BlockNode, Prism::LambdaNode, Prism::WhileNode, Prism::UntilNode, Prism::ForNode].freeze #: Array[singleton(Prism::Node)]

    # @rbs @program: Prism::Node

    # Each place is as FilteredLists gives it.
    # @rbs program: Prism::Node
    #: (Prism::Node) -> Array[FilteredLists::place]
    def self.edits(program) = new(program).edits

    # @rbs program: Prism::Node
    #: (Prism::Node) -> void
    def initialize(program)
      @program = program
    end

    #: () -> Array[FilteredLists::place]
    def edits
      all = ways(@program, [])
      all.filter_map do |way|
        call = way.last
        next unless call.is_a?(Prism::CallNode) && call.name == asked && call.arguments.nil? && call.block.nil? && !call.safe_navigation?

        file = call.receiver
        next unless file.is_a?(Prism::LocalVariableReadNode)
        next if call.location.start_line != call.location.end_line

        around = way.reverse.find { SCOPES.include?(_1.class) } || @program
        FilteredLists.over(call.location, "(#{call.slice}||::Kernel.raise)") if there?(file, call, ways(around, []))
      end
    end

    # Where a local of another name stands apart from one outside.
    SCOPES = [Prism::DefNode, Prism::ClassNode, Prism::ModuleNode, Prism::SingletonClassNode].freeze #: Array[singleton(Prism::Node)]

    private

    # The method that gives what may be nil.
    #: () -> Symbol
    def asked = :path

    # Each node, with the ones around it.
    # @rbs node: Prism::Node
    # @rbs above: Array[Prism::Node]
    #: (Prism::Node, Array[Prism::Node]) -> Array[Array[Prism::Node]]
    def ways(node, above)
      way = [*above, node]
      [way, *node.compact_child_nodes.flat_map { ways(_1, way) }]
    end

    # Whether the file is there where the call reads its path.
    # @rbs file: Prism::LocalVariableReadNode
    # @rbs call: Prism::CallNode
    # @rbs all: Array[Array[Prism::Node]]
    #: (Prism::LocalVariableReadNode, Prism::CallNode, Array[Array[Prism::Node]]) -> bool
    def there?(file, call, all)
      writes = all.select { gives?(_1.fetch(-1), file.name) }
      starts = writes.map { start(_1) } #: Array[Integer?]
      return false if writes.empty? || starts.any?(&:nil?)

      own = all.find { _1.last.equal?(call) } or return false
      first = starts.compact.min or return false
      return false if call.location.start_offset < first

      all.none? do |way|
        read = way.last
        next false unless read.is_a?(Prism::LocalVariableReadNode) && read.name == file.name && !keeps?(way)
        next true if read.location.start_offset < call.location.start_offset

        # A deletion further down runs first where both are run again.
        way.any? { |node| REPEATS.include?(node.class) && own.any? { _1.equal?(node) } && writes.none? { |write| write.any? { _1.equal?(node) } } }
      end
    end

    # Whether the node gives a local of the name a value.
    # @rbs node: Prism::Node
    # @rbs name: Symbol
    #: (Prism::Node, Symbol) -> bool
    def gives?(node, name)
      case node
      when Prism::LocalVariableWriteNode, Prism::LocalVariableOrWriteNode, Prism::LocalVariableAndWriteNode, Prism::LocalVariableOperatorWriteNode, Prism::LocalVariableTargetNode,
           Prism::RequiredParameterNode, Prism::OptionalParameterNode, Prism::RestParameterNode, Prism::KeywordRestParameterNode, Prism::BlockParameterNode,
           Prism::RequiredKeywordParameterNode, Prism::OptionalKeywordParameterNode, Prism::BlockLocalVariableNode
        node.name == name
      else false
      end
    end

    # Where a write that gives the local a new Tempfile ends, or nil for any
    # other write.
    # @rbs way: Array[Prism::Node]
    #: (Array[Prism::Node]) -> Integer?
    def start(way)
      node = way.fetch(-1)
      if node.is_a?(Prism::LocalVariableWriteNode)
        value = node.value
        return unless value.is_a?(Prism::CallNode) && %i[new open].include?(value.name) && value.block.nil? && CLASSES.include?(value.receiver&.slice)

        # A write behind a condition leaves nil on the other way, and that is
        # a call on nil itself, which this says nothing of.
        return node.location.end_offset
      end
      # `Tempfile.open("report") { |file| … }`
      node.location.end_offset if yielded?(way) { _1.name == :open && CLASSES.include?(_1.receiver&.slice) }
    end

    # Whether the node is the first parameter of the block of such a call.
    # @rbs way: Array[Prism::Node]
    # @rbs &made: (Prism::CallNode) -> boolish
    #: (Array[Prism::Node]) { (Prism::CallNode) -> boolish } -> bool
    def yielded?(way, &made)
      node = way.fetch(-1)
      return false unless node.is_a?(Prism::RequiredParameterNode)

      block = way.rindex { _1.is_a?(Prism::BlockNode) } or return false
      call = way[block - 1]
      parameters = way[block + 2]
      return false unless call.is_a?(Prism::CallNode) && yield(call)

      parameters.is_a?(Prism::ParametersNode) && parameters.requireds.first.equal?(node) && way.size == block + 4
    end

    # Whether the read of the local leaves the file where it is.
    # @rbs way: Array[Prism::Node]
    #: (Array[Prism::Node]) -> bool
    def keeps?(way)
      read, call = way[-1], way[-2]
      return KEEPS.include?(call.name) && (call.name != :close || call.arguments.nil?) if call.is_a?(Prism::CallNode) && read.equal?(call.receiver)

      copied?(way)
    end

    # Whether the read of the local hands it to a call that copies it.
    # @rbs way: Array[Prism::Node]
    #: (Array[Prism::Node]) -> bool
    def copied?(way)
      call, above = way[-2], way[-3]
      call.is_a?(Prism::ArgumentsNode) && above.is_a?(Prism::CallNode) && COPIES.include?(above.name) && HANDS.include?(above.receiver&.slice)
    end
  end
end
