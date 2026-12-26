# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require_relative "../trees"

module Sigfactory
  # Pure: a Ruby text in, the same text with the last statement of each
  # listed def written to a local of one letter and read after it out
  # (`v=S;v`), every line and column kept, with the first lines of those
  # defs. The skeleton declares an undecided method
  # as `-> untyped`, and the checker reads a body against its declared
  # result: a generic method whose type parameter only its block binds,
  # as `def get = Box.within { 1 }` with `[A] () { () -> A } -> A?`, is
  # solved from that expected untyped before the block is read. The read of
  # a local takes that expected type in place of the call, so the checker
  # types the call from its block, as it does for `value = Box.within { 1
  # }; value`, which the rounds already take. A write alone is not enough:
  # the checker hands a write's expected type on to its value.
  #
  # The rule is an allowlist: the def is written with `def ... end`, its body is a plain sequence
  # (no rescue or ensure), its last statement is a call with a literal
  # block that holds no `next` or `break` (whose values the checker does
  # not read into the block's type), that statement starts its line after
  # at least two spaces, which the write's name and `=` take in place, and
  # only blanks follow its end on its last line. Every other def is read as written. It knows Prism and
  # nothing of Steep or files.
  module GenericTails
    # The one-letter locals the write may take, the first whose name the
    # def's text never spells as a word. A name the def holds as a local is
    # out, and so is a call of a method of that name: from the write on,
    # Ruby reads the name inside the statement, its block included, as the
    # new local. Not `_`: the checker gives a write to `_` no type.
    NAMES = %i[v w u t s r q p o n m k j h g f].freeze #: Array[Symbol]

    # What the rule wrote: the text the checker reads, and the first line
    # of each def it changed.
    Rewritten = Data.define(
      :text, #: String
      :defs #: Array[Integer]
    )

    # @rbs text: String
    #: (String) -> Rewritten
    def self.rewrite(text)
      unchanged = Rewritten.new(text: text, defs: [])
      return unchanged unless text.include?("def ")

      result = Trees.of(text)
      return unchanged unless result.success?

      # Each round asks again for the same files, and one text for them all
      # lets its readers share a tree. The answer holds no text it did not
      # write: with the tree it would keep the text it was read from.
      Trees.once(result.value, :generic_tails) { written(result.value, text) } || unchanged
    end

    # The text with the writes in place, nil where the rule lists no def.
    # @rbs tree: Prism::ProgramNode
    # @rbs text: String
    #: (Prism::ProgramNode, String) -> Rewritten?
    def self.written(tree, text)
      bytes = text.b
      defs = [] #: Array[Integer]
      edits = [] #: Array[[Integer, Integer, String]]
      queue = [tree] #: Array[Prism::Node]
      while (node = queue.pop)
        queue.concat(node.compact_child_nodes)
        next unless node.is_a?(Prism::DefNode)

        range = tail_range(node, bytes)
        spelled = node.slice
        name = NAMES.find { |each| !spelled.match?(/(?<![\w@$:])#{each}(?![\w?!:])/) }
        next unless range && name

        # The write takes the two spaces before the statement, and the
        # read of it goes after the statement's end, where only blanks
        # follow on that line: no column of the text moves.
        edits << [range.first - 2, 2, "#{name}="] << [range.last, 0, ";#{name}"]
        defs << node.location.start_line
      end
      return if defs.empty?

      edits.sort_by { -_1.first }.each { |at, length, written| bytes[at, length] = written }
      Rewritten.new(text: bytes.force_encoding(text.encoding), defs: defs.sort)
    end

    # The byte offsets where the def's last statement starts and ends,
    # where the rule lists the def, else nil.
    # @rbs node: Prism::DefNode
    # @rbs bytes: String
    #: (Prism::DefNode, String) -> [Integer, Integer]?
    def self.tail_range(node, bytes)
      return nil if node.equal_loc

      body = node.body
      return nil unless body.is_a?(Prism::StatementsNode)

      last = body.body.last
      return nil unless last.is_a?(Prism::CallNode)

      block = last.block
      return nil unless block.is_a?(Prism::BlockNode) && !leaves_early?(block)

      start = last.location.start_offset
      finish = last.location.end_offset
      line_start = bytes.rindex("\n", start - 1)
      line_start = line_start ? line_start + 1 : 0
      indent = bytes[line_start...start] || ""
      return nil unless indent.size >= 2 && indent.match?(/\A +\z/)

      line_end = bytes.index("\n", finish) || bytes.size
      return nil unless (bytes[finish...line_end] || "").match?(/\A[ \t\r]*\z/)

      [start, finish]
    end

    # Whether a `next` or `break` sits anywhere in the block, nested blocks
    # and lambdas included: the rule does not tell which one it leaves.
    # @rbs node: Prism::Node
    #: (Prism::Node) -> bool
    def self.leaves_early?(node)
      return true if node.is_a?(Prism::NextNode) || node.is_a?(Prism::BreakNode)

      node.compact_child_nodes.any? { |child| !child.is_a?(Prism::DefNode) && leaves_early?(child) }
    end
  end
end
