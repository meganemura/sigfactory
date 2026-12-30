# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require_relative "matched_sizes"

module Sigfactory
  # The lists of texts of which none is empty:
  #
  #     name.split.map { |word| word[0].upcase + word[1..] }
  #     line.split(",").reject(&:empty?).each { |tag| tag[0].upcase }
  #     %w[red blue].map { |color| color[0].upcase }
  #
  # `split` with no argument leaves nothing empty, `chars` and `lines` neither,
  # and a filter that asks for it says so. `scan`, and the block of `gsub` or
  # `sub`, give what a pattern matched, which is as long as the pattern asks
  # for at the least (MatchedSizes). What only picks, sorts, or turns the
  # list around in between changes no element.
  #
  # It is pure: nodes in, the size of the shortest text out. Whether the names
  # are Ruby's own methods, and whether the text changes before it is read, is
  # TestedValues' to say. It knows Prism and nothing of the checker or files.
  module FilledTexts
    KEEPS = %i[compact drop each_with_index entries filter first last reject reverse select shuffle sort sort_by take to_a uniq].freeze #: Array[Symbol]
    CUTS = %i[chars each_char each_line lines].freeze #: Array[Symbol]

    # The methods that hand their block what the pattern matched.
    MATCHES = %i[gsub gsub! sub sub! scan].freeze #: Array[Symbol]

    # The filters that leave no empty text.
    FILTERS = { reject: %w[empty? blank?], filter: %w[present?], select: %w[present?] }.freeze #: Hash[Symbol, Array[String]]

    # The size of what the call matches at the least, nil where the call does
    # not say. `scan` with a group gives lists.
    # @rbs call: Prism::CallNode
    # @rbs program: Prism::Node
    #: (Prism::CallNode, Prism::Node) -> Integer?
    def self.matched(call, program)
      pattern, *more = call.arguments&.arguments || [] #: Array[Prism::Node]
      return if more.any? || call.safe_navigation? || (call.name == :scan && !(pattern.is_a?(Prism::RegularExpressionNode) && !pattern.content.include?("(")))

      size = MatchedSizes.whole(pattern, program)
      size if size.positive?
    end

    # The size that each text of the list has at the least, nil where the
    # code does not say.
    # @rbs list: Prism::Node
    # @rbs program: Prism::Node -- the file
    #: (Prism::Node, Prism::Node) -> Integer?
    def self.least(list, program)
      return list.elements.map { _1.is_a?(Prism::StringNode) ? _1.unescaped.length : 0 }.min if list.is_a?(Prism::ArrayNode)
      return unless list.is_a?(Prism::CallNode) && !list.safe_navigation?
      return 1 if FILTERS.fetch(list.name, []).any? { asks?(list.block, _1) }
      return (matched(list, program) if list.block.nil?) if list.name == :scan

      given = list.arguments&.arguments || [] #: Array[Prism::Node]
      return (1 if list.block.nil? && given.empty?) if CUTS.include?(list.name)
      return (1 if list.block.nil? && given.all? { _1.is_a?(Prism::StringNode) && _1.unescaped == " " }) if list.name == :split

      receiver = list.receiver
      least(receiver, program) if receiver && KEEPS.include?(list.name)
    end

    # The calls that `least` reads, for the caller to say whose they are.
    # @rbs list: Prism::Node
    #: (Prism::Node) -> Array[Prism::CallNode]
    def self.chain(list)
      return [] unless list.is_a?(Prism::CallNode)

      receiver = list.receiver
      !receiver.nil? && KEEPS.include?(list.name) && FILTERS.fetch(list.name, []).none? { asks?(list.block, _1) } ? [list, *chain(receiver)] : [list]
    end

    # Whether the node reads what the block is given first.
    # @rbs block: Prism::BlockNode
    # @rbs read: Prism::Node?
    #: (Prism::BlockNode, Prism::Node?) -> bool
    def self.given?(block, read)
      return block.parameters.is_a?(Prism::ItParametersNode) if read.is_a?(Prism::ItLocalVariableReadNode)
      return false unless read.is_a?(Prism::LocalVariableReadNode) && read.depth.zero?

      parameters = block.parameters
      return read.name == :_1 if parameters.is_a?(Prism::NumberedParametersNode)

      first = parameters.parameters&.requireds&.first if parameters.is_a?(Prism::BlockParametersNode)
      first.is_a?(Prism::RequiredParameterNode) && first.name == read.name
    end

    # Whether the block is `&:empty?`.
    # @rbs block: Prism::Node?
    # @rbs name: String
    #: (Prism::Node?, String) -> bool
    def self.asks?(block, name)
      asked = block.expression if block.is_a?(Prism::BlockArgumentNode)
      asked.is_a?(Prism::SymbolNode) && asked.unescaped == name
    end
    private_class_method :asks?
  end
end
