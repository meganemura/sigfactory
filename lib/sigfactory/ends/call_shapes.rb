# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require_relative "../trees"

module Sigfactory
  # Pure: a Ruby text in, the defs whose one exit is a call written in a
  # shape whose result a shipped contract settles, out. Each comes with the
  # line of the call the shape starts on, whose receiver the checker must
  # type as Parameters. It knows Prism and nothing of Steep, files, or Rails.
  #
  # Three shapes return Parameters whatever the request holds:
  # - `require(:key).permit(...)`: among the classes a parameter value can
  #   be, only Parameters answers permit, and permit builds a new one.
  # - `fetch(:key, {}).permit(...)`, with or without the default: fetch gives
  #   a value of the parameters as require does, and the hash as Parameters.
  # - `expect(key: [:a, :b])`: with one key and a flat list of names,
  #   permit_hash keeps the key only when its value is Parameters, and expect
  #   returns the one value it required.
  # Either may be followed by merge, reverse_merge, compact, slice, or
  # except, which build a new Parameters as permit does.
  # require with an array, expect with several keys, and expect with an
  # array of hashes or a nested hash return other things, and stay untyped.
  module CallShapes
    MERGES = %i[merge reverse_merge].freeze #: Array[Symbol]
    # The calls that keep some of the pairs.
    PARTS = %i[compact slice except].freeze #: Array[Symbol]

    # @rbs line: Integer -- the line of the def
    # @rbs call: Integer -- the line of the require, fetch, or expect call
    # @rbs name: String -- require, fetch, or expect
    # @rbs through: Array[String] -- the calls after the shape, each of which gives a new Parameters
    Found = Data.define(:line, :call, :name, :through)

    # @rbs text: String
    #: (String) -> Array[Found]
    def self.scan(text)
      found = [] #: Array[Found]
      nodes = [Trees.parse(text).value] #: Array[Prism::Node]
      nodes.each do |node|
        nodes.concat(node.compact_child_nodes)
        next unless node.is_a?(Prism::DefNode)

        shape, through = before(exit_of(node))
        start = shaped(shape) or next
        found << Found.new(line: node.location.start_line, call: start.location.start_line, name: start.name.to_s, through: through.uniq)
      end
      # A result identifies its def by line. Two defs there could share a proof.
      lines = nodes.grep(Prism::DefNode).map { _1.location.start_line }.tally
      found.reject { lines[_1.line] != 1 }
    end

    # The one value a def ends with, through statements alone: nil when a
    # return, a rescue, or an ensure gives it another way out.
    # @rbs fn: Prism::DefNode
    #: (Prism::DefNode) -> Prism::Node?
    def self.exit_of(fn)
      body = fn.body
      return unless body.is_a?(Prism::StatementsNode)
      return if fn.breadth_first_search { _1.is_a?(Prism::ReturnNode) }

      body.body.last
    end

    # What a value is before the calls that follow a shape, with their names.
    # @rbs node: Prism::Node?
    #: (Prism::Node?) -> [Prism::Node?, Array[String]]
    def self.before(node)
      return [node, []] unless node.is_a?(Prism::CallNode) && follows?(node)

      shape, through = before(node.receiver)
      [shape, [*through, node.name.to_s]]
    end

    # Whether the call builds a new Parameters from the one it is called on.
    # @rbs call: Prism::CallNode
    #: (Prism::CallNode) -> bool
    def self.follows?(call)
      return false if call.block || call.safe_navigation?

      PARTS.include?(call.name) || (MERGES.include?(call.name) && !one_argument(call).nil?)
    end

    # The names of the calls that give one value of the parameters.
    VALUES = %i[require fetch].freeze #: Array[Symbol]

    # The require, fetch, or expect call that starts a shape, or nil.
    # @rbs node: Prism::Node?
    #: (Prism::Node?) -> Prism::CallNode?
    def self.shaped(node)
      return unless node.is_a?(Prism::CallNode) && !node.block && !node.safe_navigation?
      if node.name == :permit
        inner = node.receiver
        return unless inner.is_a?(Prism::CallNode) && VALUES.include?(inner.name) && !inner.block && !inner.safe_navigation?
        return unless inner.receiver && key_of(inner).then { _1.is_a?(Prism::SymbolNode) || _1.is_a?(Prism::StringNode) }

        inner
      elsif node.name == :expect
        return unless node.receiver

        hash = one_argument(node)
        return unless hash.is_a?(Prism::KeywordHashNode) || hash.is_a?(Prism::HashNode)
        return unless hash.elements.one?

        pair = hash.elements.first
        return unless pair.is_a?(Prism::AssocNode) && (pair.key.is_a?(Prism::SymbolNode) || pair.key.is_a?(Prism::StringNode))

        list = pair.value
        return unless list.is_a?(Prism::ArrayNode) && !list.elements.empty?
        return unless list.elements.all? { _1.is_a?(Prism::SymbolNode) || _1.is_a?(Prism::StringNode) }

        node
      end
    end

    # The one key a call reads, nil where it takes anything else but the
    # hash that fetch gives for a key that is not there.
    # @rbs call: Prism::CallNode
    #: (Prism::CallNode) -> Prism::Node?
    def self.key_of(call)
      key, default, *more = call.arguments&.arguments || []
      key if more.empty? && (default.nil? || (call.name == :fetch && default.is_a?(Prism::HashNode)))
    end

    # @rbs call: Prism::CallNode
    #: (Prism::CallNode) -> Prism::Node?
    def self.one_argument(call)
      args = call.arguments&.arguments || []
      args.first if args.one?
    end
  end
end
