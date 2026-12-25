# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require "set"
require_relative "../results"
require_relative "tuple_ends"
require_relative "../trees"

module Sigfactory
  # Pure: a Ruby text in, the defs whose every exit is a symbol or an
  # integer written there out, each with the union of them, as
  # `:asc | :desc` for `def direction = up? ? :asc : :desc`.
  #
  # The union is true of the value by the text alone
  # (SIGFACTORY_LITERAL_RESULTS=1, off by default). Which of them refuse a
  # caller that runs is the checker's question (NewLines).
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

    # The symbols that each reader of signatures reads back as they are.
    PLAIN = /\A[A-Za-z_]\w*[?!]?\z/ #: Regexp

    # @rbs text: String
    #: (String) -> Array[Found]
    def self.scan(text)
      return [] unless text.include?("def ")

      parsed = Trees.parse(text)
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
  end
end
