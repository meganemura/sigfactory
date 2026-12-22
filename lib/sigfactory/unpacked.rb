# frozen_string_literal: true
# rbs_inline: enabled

require "prism"

module Sigfactory
  # Pure: a Ruby text in, the multiple assignments whose value is a list of
  # as many items as the text says, out, as `first, second = 2.times.map {
  # … }` has two. The checkers type such a list as an Array, and give each
  # target the item's type or nil, so a call on `second` reads as one on nil.
  # A note at the end of the value's line says the length:
  # `#: [::Order, ::Order]`. The item's type is the checker's own, which the
  # caller reads from the call named here. It knows Prism and nothing of
  # Steep, files, or Rails.
  module Unpacked
    # The value of one assignment: the line where it ends, where its call
    # starts, the call's name, and how many items it gives.
    # @rbs line: Integer
    # @rbs start: [Integer, Integer]
    # @rbs name: String
    # @rbs count: Integer
    Found = Data.define(:line, :start, :name, :count)

    # The methods a call of each name reaches where it gives one item for
    # each of its receiver's, or for each it is asked for. Another method of
    # the name may give any number.
    MAPS = { "map" => ["::Enumerable#map", "::Array#map"], "collect" => ["::Enumerable#collect", "::Array#collect"] }.freeze #: Hash[String, Array[String]]
    LISTS = %w[create_list build_list build_stubbed_list].to_h { [_1, ["::FactoryBot::Syntax::Methods##{_1}"]] }.freeze #: Hash[String, Array[String]]
    REACHED = MAPS.merge(LISTS).freeze #: Hash[String, Array[String]]

    # A longer list is no list of targets, and its note no line to read.
    MOST = 10 #: Integer

    # What ends a block before its last value, or its call before the last
    # item.
    JUMPS = [Prism::BreakNode, Prism::NextNode, Prism::RedoNode, Prism::RetryNode].freeze #: Array[singleton(Prism::Node)]

    # @rbs text: String
    #: (String) -> Array[Found]
    def self.scan(text)
      parsed = Prism.parse(text)
      return [] unless parsed.success?

      lines = text.lines
      nodes = [parsed.value] #: Array[Prism::Node]
      nodes.filter_map do |node|
        nodes.concat(node.compact_child_nodes)
        next unless node.is_a?(Prism::MultiWriteNode) && node.rest.nil? && node.rights.empty? && node.lefts.none?(Prism::MultiTargetNode)

        value = node.value
        next unless value.is_a?(Prism::CallNode) && (count = count_of(value)) && count.between?(node.lefts.size, MOST)

        at = value.location
        # A note needs the end of the line, and one that is there stays.
        next unless lines.fetch(at.end_line - 1).byteslice(at.end_column..).to_s.strip.empty?

        Found.new(line: at.end_line, start: [at.start_line, at.start_character_column], name: value.name.to_s, count:)
      end
    end

    # The type a call gave its items, where its type says that it is an
    # Array of them and they have one.
    # @rbs type: String
    #: (String) -> String?
    def self.item(type)
      item = type[/\A::Array\[(.*)\]\z/m, 1]
      item unless item.nil? || item.match?(/\b(?:untyped|void|top|bot|self|instance|class)\b/) || item.include?("$")
    end

    # The text with the type of each value after it, by the line where it
    # ends. A line that has a note of sigfactory's already keeps that one.
    # @rbs text: String
    # @rbs notes: Hash[Integer, String]
    #: (String, Hash[Integer, String]) -> String
    def self.noted(text, notes)
      return text if notes.empty?

      lines = text.lines
      notes.each do |line, type|
        at = lines[line - 1] or next
        lines[line - 1] = "#{at.chomp} #: #{type}#{"\n" if at.end_with?("\n")}" unless at.match?(/# @(?:type|implements)\b/)
      end
      lines.join
    end

    # @rbs call: Prism::CallNode
    #: (Prism::CallNode) -> Integer?
    def self.count_of(call)
      return if call.safe_navigation?

      arguments = call.arguments&.arguments || []
      if MAPS.key?(call.name.to_s)
        block = call.block
        length_of(call.receiver) if arguments.empty? && block.is_a?(Prism::BlockNode) && !jumps?(block)
      elsif LISTS.key?(call.name.to_s)
        asked = arguments[1]
        asked.value if call.receiver.nil? && arguments.first.is_a?(Prism::SymbolNode) && asked.is_a?(Prism::IntegerNode)
      end
    end

    # How many items the receiver of a map has: `3.times`, or an array
    # written out.
    # @rbs node: Prism::Node?
    #: (Prism::Node?) -> Integer?
    def self.length_of(node)
      case node
      when Prism::ArrayNode then node.elements.size if node.elements.none?(Prism::SplatNode)
      when Prism::CallNode
        number = node.receiver
        number.value if node.name == :times && node.arguments.nil? && node.block.nil? && !node.safe_navigation? && number.is_a?(Prism::IntegerNode)
      end
    end

    # @rbs block: Prism::BlockNode
    #: (Prism::BlockNode) -> bool
    def self.jumps?(block) = !block.breadth_first_search { |node| JUMPS.any? { node.is_a?(_1) } }.nil?

    private_class_method :count_of, :length_of, :jumps?
  end
end
