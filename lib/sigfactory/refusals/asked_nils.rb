# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require_relative "../filtered_lists"
require_relative "matched_sizes"

module Sigfactory
  # The tests that rule a nil out in words the checker does not follow:
  #
  #     return "none" if note.to_s.strip.empty?
  #     note.upcase
  #
  #     return if [note, city].any?(&:nil?)
  #     note + city
  #
  #     return unless note.to_s.match?(/\A\w+\z/)
  #     note.upcase
  #
  # `nil.to_s` is an empty string, which a pattern that asks for a character
  # does not match, and a list that has no nil has none at the place of
  # `note`. `edits` writes the plain question beside such a test, as
  # `(note.nil?||note.to_s.strip.empty?)`, which has the same answer. The
  # checker follows that one, and says what is left of its refusals.
  #
  # It is pure: a call in, the places of its text and what to write there out
  # (LiteralShapes). It knows Prism and nothing of Steep or files.
  module AskedNils
    # What gives an empty string for an empty one.
    TRIMS = %i[strip lstrip rstrip squish chomp downcase upcase].freeze #: Array[Symbol]
    EMPTY = %i[empty? blank?].freeze #: Array[Symbol]

    MATCHES = %i[=~ match match? ===].freeze #: Array[Symbol]

    CALLED = /\.to_s\b|\]\.(?:any|all|none)\?/ #: Regexp

    # Each place is as FilteredLists gives it.
    # @rbs call: Prism::CallNode
    # @rbs program: Prism::Node -- the file
    #: (Prism::CallNode, Prism::Node) -> Array[FilteredLists::place]
    def self.edits(call, program)
      place = call.location
      return [] unless place.start_line == place.end_line && !call.safe_navigation?

      if (value = text_value(call))
        return [FilteredLists.front(place, "(#{value.slice}.nil?||"), FilteredLists.behind(place, ")")]
      end
      if (value = matched_value(call, program))
        return [FilteredLists.front(place, "(!#{value.slice}.nil?&&"), FilteredLists.behind(place, ")")]
      end
      front, behind = list(call)
      front && behind ? [FilteredLists.front(place, front), FilteredLists.behind(place, behind)] : []
    end

    # The value whose text the call finds empty.
    # @rbs call: Prism::CallNode
    #: (Prism::CallNode) -> Prism::Node?
    def self.text_value(call)
      given = call.arguments&.arguments || [] #: Array[Prism::Node]
      if call.name == :==
        other = given.first
        return unless other.is_a?(Prism::StringNode) && other.unescaped.empty?
      else
        return unless EMPTY.include?(call.name) && given.empty? && call.block.nil?
      end
      of_text(call.receiver)
    end
    private_class_method :text_value

    # The value that `value.to_s` is the text of, with what is trimmed of it.
    # @rbs given: Prism::Node?
    #: (Prism::Node?) -> Prism::Node?
    def self.of_text(given)
      # @type var text: Prism::Node?
      text = given
      text = text.receiver while text.is_a?(Prism::CallNode) && TRIMS.include?(text.name) && plain?(text)
      text.receiver if text.is_a?(Prism::CallNode) && text.name == :to_s && plain?(text)
    end
    private_class_method :of_text

    # The value whose text the call finds to match a pattern that asks for a
    # character at the least.
    # @rbs call: Prism::CallNode
    # @rbs program: Prism::Node
    #: (Prism::CallNode, Prism::Node) -> Prism::Node?
    def self.matched_value(call, program)
      given = call.arguments&.arguments || [] #: Array[Prism::Node]
      return unless MATCHES.include?(call.name) && given.one? && call.block.nil?

      text, pattern = call.receiver, given.first
      text, pattern = pattern, text if of_text(pattern)
      value = of_text(text)
      value if value && !(call.name == :=== && text.equal?(call.receiver)) && MatchedSizes.whole(pattern, program).positive?
    end
    private_class_method :matched_value

    # What to write around a test of a list's elements. Without a block,
    # `all?` asks that each is there.
    # @rbs call: Prism::CallNode
    #: (Prism::CallNode) -> [String, String]?
    def self.list(call)
      list = call.receiver
      return unless list.is_a?(Prism::ArrayNode) && call.arguments.nil? && list.elements.none?(Prism::SplatNode) && list.elements.any?

      nils = list.elements.map { "#{_1.slice}.nil?||" }.join
      none = list.elements.map { "!#{_1.slice}.nil?&&" }.join
      block = call.block
      name = block.expression&.slice if block.is_a?(Prism::BlockArgumentNode)
      case [call.name, name]
      when [:any?, ":nil?"], [:any?, ":blank?"] then ["(#{nils}", ")"]
      when [:none?, ":nil?"], [:none?, ":blank?"], [:all?, ":present?"] then ["(#{none}", ")"]
      when [:all?, nil] then block ? nil : ["(#{none}", ")"]
      end
    end
    private_class_method :list

    # @rbs call: Prism::CallNode
    #: (Prism::CallNode) -> bool
    def self.plain?(call) = !call.receiver.nil? && call.arguments.nil? && call.block.nil? && !call.safe_navigation?
    private_class_method :plain?
  end
end
