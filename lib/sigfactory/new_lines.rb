# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require "set"
require_relative "trees"

module Sigfactory
  # Pure: which of the narrower types that a rule writes last a new line of
  # the checker may come from. Such a type is true of the value by the text
  # alone (LiteralEnds, BotResults), and what it may do is refuse a caller
  # that runs: `all = [direction]; all << :other`, or `name ||= stop!` with
  # a `name.upcase` after it. So Workspace writes them, asks the checker,
  # hints included, and takes back each one named here. No other type stands
  # on one, so what it does to a caller stays in the def that calls.
  # It knows Prism and nothing of Steep or files.
  module NewLines
    # A method, or a variable by its name with the `@`, the narrower type for it, and the values that a line about
    # that type may name.
    Written = Data.define(
      :owner, #: String
      :name, #: String
      :singleton, #: bool
      :type, #: String
      :values #: Array[String]
    )

    # A def, or the code around the defs of a text: the lines it spans, the
    # names it calls, its instance variables, and what it writes as a symbol, as `method(:same)` does, with
    # those of each line, its own name (nil around the defs), and whether it holds a `for` or an `ensure`, which
    # writes a local again with no word from the checker.
    Scope = Data.define(
      :lines, #: Range[Integer]
      :names, #: Set[String]
      :at, #: Hash[Integer, Set[String]]
      :name, #: String?
      :silent #: bool
    )

    # What the checker says of a branch that no value reaches. With the
    # narrower type it knows that, and it is right.
    UNREACHED = %w[Ruby::UnreachableBranch Ruby::UnreachableValueBranch].freeze #: Array[String]

    # The defs of a text and the code around them. A def in a def is part of
    # the outer one.
    # @rbs text: String
    #: (String) -> Array[Scope]
    def self.scopes(text)
      root = Trees.parse(text).value
      found = [] #: Array[Scope]
      tops = [root] #: Array[Prism::Node]
      while (top = tops.shift)
        at = {} #: Hash[Integer, Set[String]]
        silent = false
        queue = top.compact_child_nodes
        while (node = queue.shift)
          if node.is_a?(Prism::DefNode) && top.equal?(root)
            tops << node
            next
          end
          queue.concat(node.compact_child_nodes)
          case node
          when Prism::CallNode then (at[(node.message_loc || node.location).start_line] ||= Set.new) << node.name.to_s
          when Prism::InstanceVariableReadNode, Prism::InstanceVariableWriteNode, Prism::InstanceVariableOrWriteNode then (at[node.location.start_line] ||= Set.new) << (_ = node).name.to_s
          when Prism::SymbolNode then (at[node.location.start_line] ||= Set.new) << node.unescaped
          end
          silent ||= node.is_a?(Prism::ForNode) || node.is_a?(Prism::EnsureNode)
        end
        found << Scope.new(lines: top.location.start_line..top.location.end_line, names: at.values.reduce(Set.new) { |all, each| all | each }, at: at, name: (top.name.to_s if top.is_a?(Prism::DefNode)), silent: silent)
      end
      found
    end

    # Those of the types left that a new line may come from: the ones of the
    # methods that the line itself names, else of those that the def around
    # it calls, else that def's own, and of these the ones with a value that
    # the message names, where there is one. Where the wrong ones went, the line is still there
    # and is asked about again. A line in code that no scope holds, as in a
    # template, may come from any.
    # @rbs message: String
    # @rbs line: Integer
    # @rbs scope: Scope?
    # @rbs left: Array[Written]
    #: (String, Integer, Scope?, Array[Written]) -> Array[Written]
    def self.blamed(message, line, scope, left)
      words = message.scan(/:?[\w?!-]+/)
      here = scope&.at&.fetch(line, nil)
      called = here ? left.select { here.include?(_1.name) } : [] #: Array[Written]
      called = left.select { scope.names.include?(_1.name) } if scope && called.empty?
      called = left.select { scope.name == _1.name } if scope && called.empty?
      called = left if called.empty?
      said = called.select { words.intersect?(_1.values) }
      said.empty? ? called : said
    end
  end
end
