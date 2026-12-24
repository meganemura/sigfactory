# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require_relative "../trees"

module Sigfactory
  # The calls that give Parameters whatever the request holds, though the
  # checker has no type for the value that they start from:
  # - `params.require(:key).permit(...)`: among the classes a parameter value
  #   can be, only Parameters answers permit.
  # - `params.fetch(:key, {}).permit(...)`, with or without the default: fetch
  #   gives a value of the parameters as require does, and the hash as
  #   Parameters.
  # - `params.expect(key: [:a, :b])`: with one key and a flat list of names,
  #   permit_hash keeps the key only when its value is Parameters, and expect
  #   returns the one value it required.
  # require with an array, expect with several keys, and expect with an array
  # of hashes or a nested hash return other things, and stay untyped.
  #
  # The rounds of body inference read a method of SIGNATURE in place of the
  # require, the fetch, or the expect (`params.requir_(:key).permit(...)`),
  # which only they declare, and only on Parameters: the checker gives the
  # call no type on any other receiver. A check reads the text as it is.
  #
  # Pure: a text in, and the text of the rounds out, with every line and
  # column kept. The caller says whether permit holds in the app. It knows
  # Prism and nothing of Steep, files, or Rails.
  module CallShapes
    # The stand-ins, each as long as the name it takes the place of, with the
    # method of ActionController::Parameters that it stands for.
    STAND_INS = { require: "requir_", fetch: "fetc_", expect: "expec_" }.freeze #: Hash[Symbol, String]
    SIGNATURE = "class ActionController::Parameters\n#{STAND_INS.each_value.map { "  def #{_1}: (*untyped, **untyped) -> ::ActionController::Parameters\n" }.join}end\n" #: String
    QUOTED = /\.(#{STAND_INS.each_value.to_a.join("|")})\(/ #: Regexp

    # What a text holds that has a shape, for a look that parses nothing.
    LIKELY = /\.(?:permit|expect)\b/ #: Regexp

    # The text of the rounds.
    # @rbs text: String
    #: (String) -> String
    def self.written(text)
      starts = of(text)
      return text if starts.empty?

      bytes = text.b
      starts.each do |start|
        at = start.message_loc or next
        bytes[at.start_offset, at.length] = STAND_INS.fetch(start.name).b
      end
      bytes.force_encoding(text.encoding)
    end

    # A quote from the text of the rounds, as the app wrote it.
    # @rbs quote: String
    #: (String) -> String
    def self.unwritten(quote) = quote.gsub(QUOTED) { |found| ".#{STAND_INS.key(found[1..-2].to_s)}(" }

    # The method that a stand-in stands for.
    # @rbs method: String
    #: (String) -> Symbol?
    def self.named(method) = STAND_INS.key(method)

    # The require, fetch, or expect call of each shape in a text.
    # @rbs text: String
    #: (String) -> Array[Prism::CallNode]
    def self.of(text)
      return [] if !text.valid_encoding? || !text.match?(LIKELY)

      result = Trees.of(text)
      return [] unless result.success?

      found = [] #: Array[Prism::CallNode]
      waiting = [result.value] #: Array[Prism::Node]
      while (node = waiting.pop)
        waiting.concat(node.compact_child_nodes)
        found.concat([shaped(node)].compact)
      end
      found
    end

    # The names of the calls that give one value of the parameters.
    VALUES = %i[require fetch].freeze #: Array[Symbol]

    # The require, fetch, or expect call that starts a shape, or nil.
    # @rbs node: Prism::Node
    #: (Prism::Node) -> Prism::CallNode?
    def self.shaped(node)
      return unless node.is_a?(Prism::CallNode) && !node.safe_navigation?
      if node.name == :permit
        inner = node.receiver
        return unless inner.is_a?(Prism::CallNode) && VALUES.include?(inner.name) && plain?(inner)

        inner if key_of(inner).then { _1.is_a?(Prism::SymbolNode) || _1.is_a?(Prism::StringNode) }
      elsif node.name == :expect && plain?(node)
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

    # A call on a receiver, with a dot and with no block.
    # @rbs call: Prism::CallNode
    #: (Prism::CallNode) -> bool
    def self.plain?(call) = !call.receiver.nil? && call.block.nil? && !call.safe_navigation?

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
