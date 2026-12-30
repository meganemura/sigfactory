# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require_relative "../filtered_lists"
require_relative "tested_slices"

module Sigfactory
  # The slices of what a group of a pattern matched, where the group is never
  # shorter than the slice asks for:
  #
  #     return unless line =~ /(#\w+)/
  #     tag = $1
  #     tag[1..].downcase
  #
  # `least` reads how many characters a group has at the least. `edits` takes
  # the reads of a group that a match right in front settles (MatchValues) and
  # writes `(tag[1..]||::Kernel.raise)` for each such slice, there or of the
  # local that keeps the text. Any pattern of the def may be the one that
  # matched, so each that has the group has to be long enough.
  #
  # It is pure: nodes and the source of patterns in, numbers and the places of
  # the text out. It knows Prism and nothing of Steep or files.
  module MatchedSizes
    # The letters behind a backslash that match a place and no character, and
    # the ones whose length is not read here.
    PLACES = "bBAzZGK" #: String
    UNREAD = /\A[xupPcCMkgRX0-9]/ #: Regexp

    ONCE_OR_MORE = /\G\{(\d+)(,\d*)?\}/ #: Regexp
    AT_MOST = /\G\{,\d+\}/ #: Regexp

    # The methods that leave the text another one.
    CHANGES = %i[clear replace []= force_encoding setbyte].freeze #: Array[Symbol]

    # How many characters the group of the pattern matches at the least, 0
    # where the source does not say. The source is read without the x flag.
    # @rbs source: String
    # @rbs number: Integer
    #: (String, Integer) -> Integer
    def self.least(source, number)
      at = opening(source, number) or return 0
      size, = measured(source, at + 1)
      size || 0
    end

    # How many characters what the pattern matches has at the least: one that
    # is written out, or a constant that the file gives one once.
    # @rbs node: Prism::Node?
    # @rbs program: Prism::Node
    #: (Prism::Node?, Prism::Node) -> Integer
    def self.whole(node, program)
      source = source_of(node, program, 0) or return 0
      # What stands in front of `\K` is asked for and not matched.
      source.include?("\\K") ? 0 : least("(#{source})", 1)
    end

    # The source of the pattern with those of the constants in it.
    # @rbs node: Prism::Node?
    # @rbs program: Prism::Node
    # @rbs depth: Integer
    #: (Prism::Node?, Prism::Node, Integer) -> String?
    def self.source_of(node, program, depth)
      case node
      when Prism::RegularExpressionNode then node.content unless node.extended?
      when Prism::InterpolatedRegularExpressionNode
        return if node.extended?

        parts = node.parts.map do |part|
          next part.content if part.is_a?(Prism::StringNode)

          held = part.statements&.body || [] if part.is_a?(Prism::EmbeddedStatementsNode)
          only = held.first if held&.one?
          # A String there may hold any part of a pattern.
          source = source_of(only, program, depth) if only.is_a?(Prism::ConstantReadNode)
          "(?:#{source})" if source
        end
        parts.join if parts.all?
      when Prism::ConstantReadNode
        writes = [] #: Array[Prism::ConstantWriteNode]
        inside(program) { writes << _1 if _1.is_a?(Prism::ConstantWriteNode) && _1.name == node.name }
        source_of(writes.first&.value, program, depth + 1) if writes.one? && depth < 3
      end
    end
    private_class_method :source_of

    # Where the group opens.
    # @rbs source: String
    # @rbs number: Integer
    #: (String, Integer) -> Integer?
    def self.opening(source, number)
      count = 0
      at = 0
      while at < source.size
        case source[at]
        when "\\" then at += 1
        when "["
          close = class_end(source, at) or return
          at = close
        when "("
          count += 1 if source[at + 1] != "?"
          return at if count == number && source[at + 1] != "?"
        end
        at += 1
      end
      nil
    end
    private_class_method :opening

    # The least size of what stands from the place to the end of its bracket,
    # with the place of that end; no size where it is not read.
    # @rbs source: String
    # @rbs at: Integer
    #: (String, Integer) -> [Integer?, Integer]
    def self.measured(source, at)
      sizes = [] #: Array[Integer]
      size = 0
      while at < source.size
        one = 1
        case (letter = source[at].to_s)
        when ")" then return [[*sizes, size].min, at]
        when "|"
          sizes << size
          size = 0
          at += 1
          next
        when "("
          open = source[at + 1] == "?" ? source[at + 1..].to_s[/\A\?(?:m?(?:-[mi]+)?:|=|!|<=|<!|>)/] : "" #: String?
          return [nil, at] if open.nil?

          inner, at = measured(source, at + 1 + open.size)
          return [nil, at] if inner.nil?

          one = open.match?(/[=!]/) ? 0 : inner
        when "["
          close = class_end(source, at) or return [nil, source.size]
          at = close
        when "\\"
          at += 1
          return [nil, at] if UNREAD.match?(source[at].to_s)

          one = 0 if PLACES.include?(source[at].to_s)
        when "^", "$", "\0" then one = 0
        end
        times, at = repeated(source, at + 1)
        size += one * times
      end
      [[*sizes, size].min, at]
    end
    private_class_method :measured

    # How often what stands in front of the place matches at the least, with
    # the place behind what says so.
    # @rbs source: String
    # @rbs at: Integer
    #: (String, Integer) -> [Integer, Integer]
    def self.repeated(source, at)
      times = 1
      loop do
        if (found = ONCE_OR_MORE.match(source, at))
          at = found.end(0).to_i
          # `{2}?` is two or none.
          times = source[at] == "?" && found[2].nil? ? 0 : times * found[1].to_i
        elsif (found = AT_MOST.match(source, at))
          at = found.end(0).to_i
          times = 0
        elsif "?*".include?(source[at] || " ")
          at += 1
          times = 0
        elsif source[at] == "+"
          at += 1
          # `+?` asks for as few as there may be, and `++` for all, both for one.
          at += 1 if "?+".include?(source[at] || " ")
        else
          return [times, at]
        end
      end
    end
    private_class_method :repeated

    # @rbs source: String
    # @rbs at: Integer
    #: (String, Integer) -> Integer?
    def self.class_end(source, at) = MatchValues.class_end(source, at)
    private_class_method :class_end

    # @rbs ways: Array[Array[Prism::Node]] -- each settled read of a group, with the nodes around it
    # @rbs &sources: (Prism::Node) -> Array[[String, Integer, bool]] -- by such a read, the pattern of each match in the def with the number of the group, and whether case counts
    #: (Array[Array[Prism::Node]]) { (Prism::Node, Prism::Node) -> Array[[String, Integer, bool]] } -> Array[FilteredLists::place]
    def self.edits(ways, &sources)
      places = [] #: Array[FilteredLists::place]
      ways.each do |way|
        read = way.last or next
        around = way.reverse.find { _1.is_a?(Prism::DefNode) } || way.first || read
        kept = named(way, around)
        parent = way.at(-2)
        calls = kept ? calls_on(kept, around) : [] #: Array[Prism::CallNode]
        calls << parent if parent.is_a?(Prism::CallNode) && parent.receiver.equal?(read)
        calls = calls.select { TestedSlices.slice?(_1) && TestedSlices.needs(_1) }
        next if calls.empty?

        # Where case does not count, one letter may stand for three: `ﬃ`.
        least = sources.call(read, around).map { |source, number, cased| cased ? least(source, number) : (least(source, number) / 3.0).ceil }.min || 0
        calls.each do |call|
          places << FilteredLists.front(call.location, "(") << FilteredLists.behind(call.location, "||::Kernel.raise)") if TestedSlices.needs(call).to_i <= least
        end
      end
      places
    end

    # The local that the read is given to, where nothing else gives it a value
    # or changes the text.
    # @rbs way: Array[Prism::Node]
    # @rbs around: Prism::Node
    #: (Array[Prism::Node], Prism::Node) -> Symbol?
    def self.named(way, around)
      read = way.last
      parent = way.at(-2)
      above = way.at(-3)
      name = if parent.is_a?(Prism::LocalVariableWriteNode) then parent.name
             elsif parent.is_a?(Prism::ArrayNode) && above.is_a?(Prism::MultiWriteNode) && parent.elements.none?(Prism::SplatNode)
               target = above.lefts[parent.elements.index { _1.equal?(read) } || above.lefts.size]
               target.name if target.is_a?(Prism::LocalVariableTargetNode)
             end
      return if name.nil?

      gives = 0
      inside(around) do |node|
        gives += 1 if FilteredLists.gives?(node, name)
        return if node.is_a?(Prism::CallNode) && named?(node.receiver, name) && (node.name.end_with?("!") || CHANGES.include?(node.name))
      end
      name if gives == 1
    end
    private_class_method :named

    # @rbs name: Symbol
    # @rbs around: Prism::Node
    #: (Symbol, Prism::Node) -> Array[Prism::CallNode]
    def self.calls_on(name, around)
      found = [] #: Array[Prism::CallNode]
      inside(around) { found << _1 if _1.is_a?(Prism::CallNode) && named?(_1.receiver, name) }
      found
    end
    private_class_method :calls_on

    # @rbs node: Prism::Node?
    # @rbs name: Symbol
    #: (Prism::Node?, Symbol) -> bool
    def self.named?(node, name) = node.is_a?(Prism::LocalVariableReadNode) && node.name == name
    private_class_method :named?

    # @rbs node: Prism::Node
    # @rbs &block: (Prism::Node) -> void
    #: (Prism::Node) { (Prism::Node) -> void } -> void
    def self.inside(node, &block)
      yield node
      node.compact_child_nodes.each { inside(_1, &block) }
    end
    private_class_method :inside
  end
end
