# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require "set"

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
    # A method, the narrower type for it, and the values that a line about
    # that type may name.
    Written = Data.define(
      :owner, #: String
      :name, #: String
      :singleton, #: bool
      :type, #: String
      :values #: Array[String]
    )

    # A def, or the code around the defs of a text: the lines it spans, the
    # names it calls, and whether it holds a `for` or an `ensure`, which
    # writes a local again with no word from the checker.
    Scope = Data.define(
      :lines, #: Range[Integer]
      :names, #: Set[String]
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
      root = Prism.parse(text).value
      found = [] #: Array[Scope]
      tops = [root] #: Array[Prism::Node]
      while (top = tops.shift)
        names = Set.new #: Set[String]
        silent = false
        queue = top.compact_child_nodes
        while (node = queue.shift)
          if node.is_a?(Prism::DefNode) && top.equal?(root)
            tops << node
            next
          end
          queue.concat(node.compact_child_nodes)
          names << node.name.to_s if node.is_a?(Prism::CallNode)
          silent ||= node.is_a?(Prism::ForNode) || node.is_a?(Prism::EnsureNode)
        end
        found << Scope.new(lines: top.location.start_line..top.location.end_line, names: names, silent: silent)
      end
      found
    end

    # Those of the types left that a new line may come from: the ones of the
    # methods that the def around the line calls, and of these the ones with
    # a value that the line names, where there is one. A line in code that no
    # scope holds, as in a template, may come from any.
    # @rbs message: String
    # @rbs scope: Scope?
    # @rbs left: Array[Written]
    #: (String, Scope?, Array[Written]) -> Array[Written]
    def self.blamed(message, scope, left)
      words = message.scan(/:?[\w?!-]+/)
      called = scope ? left.select { scope.names.include?(_1.name) } : [] #: Array[Written]
      called = left if called.empty?
      said = called.select { words.intersect?(_1.values) }
      said.empty? ? called : said
    end
  end
end
