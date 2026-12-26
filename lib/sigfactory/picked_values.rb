# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require_relative "trees"

module Sigfactory
  # Pure: a Ruby text in, the same text with a call that gives an element in
  # place of each pick from a list written out (`[soon, ends_at].min` as
  # `[soon, ends_at][0] `), every line and column kept, out. Ruby gives nil
  # there for an empty list alone, and its signatures cannot say that this
  # one is not empty. The value is one of the elements, which is what the
  # call gives by the signatures: an element that may be nil stays one.
  #
  # A check reads an index. The rounds of body inference read an index as
  # one that may give nil, so they read a method of SIGNATURE, which only
  # they declare.
  #
  # The rule is an allowlist: the list is an array literal with an element
  # that is no splat, and the pick takes no argument and no block and stands
  # right behind the bracket. The caller names the picks, without those that
  # some code of the app gives another body. It knows Prism and nothing of
  # Steep or files.
  module PickedValues
    # Array's methods that give one element, and nil only where there is none.
    NAMES = %i[min max first last sample].freeze #: Array[Symbol]

    # What a text holds that has such a pick, for a look that parses nothing.
    LIKELY = /\]\.(?:#{NAMES.join("|")})\b/ #: Regexp

    INDEX = "[0]" #: String

    # The methods of the rounds, each no longer than the pick it stands for,
    # so a reason can say the pick as the app wrote it.
    ELEMENTS = { min: "mi_", max: "ma_", first: "fi_", last: "la_", sample: "sa_" }.freeze #: Hash[Symbol, String]
    SIGNATURE = "class Array[unchecked out Elem]\n#{ELEMENTS.each_value.map { "  def #{_1}: () -> Elem\n" }.join}end\n" #: String
    STAND_IN = /\]\.(?:#{ELEMENTS.map { |name, method| "#{method} {0,#{name.length - method.length}}" }.join("|")})/ #: Regexp

    # @rbs text: String
    # @rbs names: Array[Symbol]
    # @rbs rounds: bool
    #: (String, Array[Symbol], ?rounds: bool) -> String
    def self.written(text, names, rounds: false)
      return text if names.empty? || !text.valid_encoding? || !text.match?(LIKELY)

      result = Trees.parse(text)
      return text unless result.success?

      bytes = text.b
      waiting = [result.value] #: Array[Prism::Node]
      while (node = waiting.pop)
        waiting.concat(node.compact_child_nodes)
        next unless node.is_a?(Prism::CallNode) && names.include?(node.name) && pick?(node)

        from = node.receiver&.location&.end_offset.to_i
        length = node.location.end_offset - from
        bytes[from, length] = (rounds ? ".#{ELEMENTS.fetch(node.name)}" : INDEX).ljust(length)
      end
      bytes.force_encoding(text.encoding)
    end

    # A quote from the text of the rounds, as the app wrote it.
    # @rbs quote: String
    #: (String) -> String
    def self.unwritten(quote) = quote.include?("_") ? quote.gsub(STAND_IN) { |found| "].#{ELEMENTS.key(found[2, 3].to_s)}" } : quote

    # A keyword hash of splats alone can disappear. Braces make the hash
    # itself an element, even if all its entries disappear.
    # @rbs node: Prism::Node
    #: (Prism::Node) -> bool
    def self.element?(node)
      case node
      when Prism::SplatNode, Prism::AssocSplatNode then false
      when Prism::KeywordHashNode then node.elements.any? { _1.is_a?(Prism::AssocNode) }
      else true
      end
    end

    # @rbs call: Prism::CallNode
    #: (Prism::CallNode) -> bool
    def self.pick?(call)
      list = call.receiver
      return false unless list.is_a?(Prism::ArrayNode) && list.closing_loc && list.elements.any? { element?(_1) }

      call.arguments.nil? && call.block.nil? && call.opening_loc.nil? && !call.safe_navigation? && call.slice.byteslice(list.location.length..) == ".#{call.name}"
    end
    private_class_method :pick?
  end
end
