# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require "set"
require_relative "results"
require_relative "tuple_ends"

module Sigfactory
  # Pure: a Ruby text in, the defs whose every exit is a symbol or an
  # integer written there out, each with the union of them, as
  # `:asc | :desc` for `def direction = up? ? :asc : :desc`.
  #
  # The union is true of the value by the text alone
  # (SIGFACTORY_LITERAL_RESULTS=1, off by default). What it may do is refuse
  # a caller: `all = [direction]; all << :other` runs, and the checker takes
  # the list for one of these two. So Workspace writes the unions last, asks
  # the checker, hints included, and takes back each one that a new line may
  # come from (blamed). A union never gives another method or variable its
  # type, so what it does to a caller stays in the def that calls.
  #
  # A string is left out: `dup` and `+text` give a new one that can change,
  # and RBS says that it is the literal still. It knows Prism and nothing of
  # Steep or files.
  module LiteralEnds
    # A def of the rule: the line it opens on, its name, the class of its
    # values, the values as RBS writes them, and whether nil is one too.
    Found = Data.define(
      :line, #: Integer
      :name, #: String
      :of, #: String
      :values, #: Array[String]
      :nils #: bool
    )

    # A def, or the code around the defs of a text: the lines it spans, the
    # names it calls, and whether it holds a `for` or an `ensure`, which
    # writes a local again with no word from the checker.
    Scope = Data.define(
      :lines, #: Range[Integer]
      :names, #: Set[String]
      :silent #: bool
    )

    # The symbols that each reader of signatures reads back as they are.
    PLAIN = /\A[A-Za-z_]\w*[?!]?\z/ #: Regexp

    # What the checker says of a branch that no value reaches. With the
    # union it knows that, and it is right.
    UNREACHED = %w[Ruby::UnreachableBranch Ruby::UnreachableValueBranch].freeze #: Array[String]

    # @rbs text: String
    #: (String) -> Array[Found]
    def self.scan(text)
      return [] unless text.include?("def ")

      parsed = Prism.parse(text)
      return [] unless parsed.success?

      found = [] #: Array[Found]
      queue = [parsed.value] #: Array[Prism::Node]
      while (node = queue.shift)
        queue.concat(node.compact_child_nodes)
        next unless node.is_a?(Prism::DefNode)

        each = of(node)
        found << each if each
      end
      found.sort_by(&:line)
    end

    # @rbs node: Prism::DefNode
    #: (Prism::DefNode) -> Found?
    def self.of(node)
      exits = (ends(node.body) + returned(node.body)).uniq
      return nil if exits.include?("")

      values = (exits - ["nil"]).sort
      kinds = values.map { _1.start_with?(":") ? "::Symbol" : "::Integer" }.uniq
      return nil if values.size < 2 || kinds.size > 1

      Found.new(line: node.location.start_line, name: node.name.to_s, of: kinds.fetch(0), values: values, nils: exits.include?("nil"))
    end

    # The values a body ends with, each as RBS writes it, and "" for one
    # that is no such literal. An exit that raises gives none.
    # @rbs node: Prism::Node?
    #: (Prism::Node?) -> Array[String]
    def self.ends(node)
      case node
      when nil, Prism::NilNode then ["nil"]
      when Prism::SymbolNode then [node.unescaped.match?(PLAIN) ? ":#{node.unescaped}" : ""]
      when Prism::IntegerNode then [node.value.to_s]
      when Prism::StatementsNode then ends(node.body.last)
      when Prism::ParenthesesNode then ends(node.body)
      when Prism::ReturnNode then []
      when Prism::IfNode then ends(node.statements) + ends(node.subsequent)
      when Prism::UnlessNode then ends(node.statements) + ends(node.else_clause)
      when Prism::ElseNode then ends(node.statements)
      when Prism::CaseNode then node.conditions.flat_map { ends(_1.statements) } + ends(node.else_clause)
      when Prism::CallNode then node.receiver.nil? && node.block.nil? && TupleEnds::RAISES.include?(node.name) ? [] : [""]
      else [""]
      end
    end

    # The values of each `return` in the def, those of its blocks included.
    # @rbs body: Prism::Node?
    #: (Prism::Node?) -> Array[String]
    def self.returned(body)
      found = [] #: Array[String]
      queue = [body].compact #: Array[Prism::Node]
      while (node = queue.shift)
        next if node.is_a?(Prism::DefNode)

        queue.concat(node.compact_child_nodes)
        next unless node.is_a?(Prism::ReturnNode)

        values = node.arguments&.arguments || []
        found.concat(values.size > 1 ? [""] : ends(values.first))
      end
      found
    end

    # The union, where the type Results gave the method is the class of its
    # values, with nil beside it where the text has one. nil otherwise.
    # @rbs found: Found
    # @rbs type: String?
    #: (Found, String?) -> String?
    def self.union(found, type)
      held = type && Results.spelled(type).to_set
      return nil unless held == (found.nils ? Set[found.of, "nil"] : Set[found.of])

      [*found.values, *("nil" if found.nils)].join(" | ")
    end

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

    # The names of the methods that a new line of the checker may come from,
    # of those left: one that the def around the line calls, and of these the
    # ones with a value that the line names, where there is one. A line in
    # code that no scope holds, as in a template, may come from any.
    # @rbs message: String
    # @rbs scope: Scope?
    # @rbs left: Array[Found]
    #: (String, Scope?, Array[Found]) -> Array[Found]
    def self.blamed(message, scope, left)
      words = message.scan(/:?[\w?!-]+/)
      called = scope ? left.select { scope.names.include?(_1.name) } : [] #: Array[Found]
      called = left if called.empty?
      said = called.select { words.intersect?(_1.values) }
      said.empty? ? called : said
    end
  end
end
