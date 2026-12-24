# frozen_string_literal: true
# rbs_inline: enabled

require "prism"

module Sigfactory
  # What a reader gives for the elements that a list has kept for it:
  #
  #     orders.select(&:note).map { |order| order.note.upcase }
  #     orders.reject { |order| order.placed_at.nil? }.sort_by(&:placed_at)
  #     Order.where.not(note: nil).find_each { |order| puts order.note.upcase }
  #
  # The first block has asked each element, or the query has, and the checker
  # forgets it with the end of the block. `edits` writes the same question at
  # the head of the next block, as `raise unless(order.note);`, where the
  # checker follows it for a reader that gives one value.
  #
  # Only a question whose answer the text shows counts: a reader, or a chain
  # of them, alone or with `nil?`, `present?`, or `blank?`. Between the two
  # blocks only calls stand that hand on some of the same elements (KEEPS).
  # A query for a column that is no nil says nothing of an association of the
  # name, whose row may be gone.
  #
  # It is pure: a call, the names of the associations, and what the calls of
  # the text reach in, the places of its text and what to write there out
  # (LiteralShapes). It knows Prism and nothing of Steep or files.
  module FilteredReaders
    PICKS = %i[select filter find_all reject].freeze #: Array[Symbol]

    # Ruby's methods and those of a query that hand on some of the elements
    # in some order, each as it is.
    KEEPS = %i[
      select filter find_all reject sort sort_by reverse uniq compact to_a first last take drop shuffle
      where order reorder reverse_order limit offset includes preload eager_load joins left_joins distinct references strict_loading readonly lock load records
    ].freeze #: Array[Symbol]

    # The methods whose block takes an element first.
    TAKES = %i[
      map collect flat_map filter_map each find_each sum sort_by min_by max_by group_by index_by index_with partition any? all? none? count each_with_index each_with_object to_h
      select filter find_all reject find detect uniq to_set
    ].freeze #: Array[Symbol]

    # Who answers these calls: Ruby's lists, and the queries of Active Record
    # and of a model.
    OWNERS = /\A::(?:Array|Enumerable|Set)\z|\A::ActiveRecord::|::(?:ActiveRecord_\w+|_WhereChain)\z/ #: Regexp

    ELEMENT = "_e" #: String

    # Each place is as FilteredLists gives it.
    # @rbs call: Prism::CallNode
    # @rbs associations: Set[String]
    # @rbs &reached: (Prism::CallNode) -> Array[String]
    #: (Prism::CallNode, Set[String]) { (Prism::CallNode) -> Array[String] } -> Array[FilteredLists::place]
    def self.edits(call, associations, &reached)
      return [] unless TAKES.include?(call.name) && call.receiver.is_a?(Prism::CallNode)

      asked = questions(call.receiver, associations, reached)
      return [] if asked.empty?

      case block = call.block
      when Prism::BlockNode
        body = block.body
        name = first_name(block)
        return [] unless name && body.is_a?(Prism::StatementsNode) && (first = body.body.first)

        [FilteredLists.front(first.location, "#{head(asked, name)};")]
      when Prism::BlockArgumentNode
        symbol = block.expression
        from = call.opening_loc
        to = call.closing_loc
        return [] unless symbol.is_a?(Prism::SymbolNode) && symbol.unescaped.match?(/\A[a-z_]\w*[?!]?\z/) && call.arguments.nil? && from && to && from.start_line == to.end_line

        [FilteredLists.over(from.join(to), "{|#{ELEMENT}|#{head(asked, ELEMENT)};#{ELEMENT}.#{symbol.unescaped}}")]
      else []
      end
    end

    # @rbs asked: Array[String]
    # @rbs name: String
    #: (Array[String], String) -> String
    def self.head(asked, name) = "raise unless(#{asked.uniq.map { |question| question.gsub("\0") { name } }.join("&&")})"
    private_class_method :head

    # What the calls in front have asked of each element, each question with
    # "\0" for the element.
    # @rbs node: Prism::Node?
    # @rbs associations: Set[String]
    # @rbs reached: ^(Prism::CallNode) -> Array[String]
    #: (Prism::Node?, Set[String], ^(Prism::CallNode) -> Array[String]) -> Array[String]
    def self.questions(node, associations, reached)
      found = [] #: Array[String]
      # @type var node: Prism::Node?
      while node.is_a?(Prism::CallNode)
        if node.name == :not
          found.concat(columns(node, associations)) if known?(node, reached)
          break
        end
        break unless KEEPS.include?(node.name) && known?(node, reached)

        found.concat(picked(node)) if PICKS.include?(node.name)
        node = node.receiver
      end
      found
    end
    private_class_method :questions

    # @rbs node: Prism::CallNode
    # @rbs reached: ^(Prism::CallNode) -> Array[String]
    #: (Prism::CallNode, ^(Prism::CallNode) -> Array[String]) -> bool
    def self.known?(node, reached)
      names = reached.call(node)
      !names.empty? && names.all? { OWNERS.match?(_1.split(/[#.](?=[^#.]*\z)/).first.to_s) }
    end
    private_class_method :known?

    # The column that `where.not(note: nil)` asks for. With two of them, a row
    # may still lack one.
    # @rbs node: Prism::CallNode
    # @rbs associations: Set[String]
    #: (Prism::CallNode, Set[String]) -> Array[String]
    def self.columns(node, associations)
      only, *more = node.arguments&.arguments || []
      return [] unless only.is_a?(Prism::KeywordHashNode) && more.empty? && only.elements.one?

      pair = only.elements.first
      return [] unless pair.is_a?(Prism::AssocNode) && pair.value.is_a?(Prism::NilNode) && (key = pair.key).is_a?(Prism::SymbolNode)

      name = key.unescaped
      name.match?(/\A[a-z_]\w*\z/) && !associations.include?(name) ? ["!\0.#{name}.nil?"] : []
    end
    private_class_method :columns

    # @rbs node: Prism::CallNode
    #: (Prism::CallNode) -> Array[String]
    def self.picked(node)
      return [] if node.arguments

      kept = node.name != :reject
      case block = node.block
      when Prism::BlockArgumentNode
        symbol = block.expression
        return [] unless symbol.is_a?(Prism::SymbolNode) && symbol.unescaped.match?(/\A[a-z_]\w*\z/)

        [kept ? "\0.#{symbol.unescaped}" : "!\0.#{symbol.unescaped}"]
      when Prism::BlockNode
        body = block.body
        name = first_name(block)
        return [] unless name && body.is_a?(Prism::StatementsNode) && body.body.one? && (test = body.body.first)

        asked(test, name, kept)
      else []
      end
    end
    private_class_method :picked

    # The questions that a test has answered with yes, or with no.
    # @rbs test: Prism::Node
    # @rbs name: String
    # @rbs yes: bool
    #: (Prism::Node, String, bool) -> Array[String]
    def self.asked(test, name, yes)
      case test
      when Prism::AndNode then return yes ? asked(test.left, name, yes) + asked(test.right, name, yes) : []
      when Prism::OrNode then return yes ? [] : asked(test.left, name, yes) + asked(test.right, name, yes)
      when Prism::ParenthesesNode
        inner = test.body
        return inner.is_a?(Prism::StatementsNode) && inner.body.one? && (only = inner.body.first) ? asked(only, name, yes) : []
      when Prism::CallNode
        inner = test.receiver
        return asked(inner, name, !yes) if test.name == :! && inner

        if test.arguments.nil? && test.block.nil? && (read = reader(inner, name))
          return [read] if test.name == (yes ? :present? : :blank?)
          return ["!#{read}.nil?"] if test.name == :nil? && !yes
        end
      end
      read = reader(test, name) or return []
      [yes ? read : "!#{read}"]
    end
    private_class_method :asked

    # The text of a chain of readers on the element.
    # @rbs node: Prism::Node?
    # @rbs name: String
    #: (Prism::Node?, String) -> String?
    def self.reader(node, name)
      return unless node.is_a?(Prism::CallNode) && node.arguments.nil? && node.block.nil? && node.opening_loc.nil? && node.name.match?(/\A[a-z_]\w*\??\z/)

      inner = node.receiver or return
      on = element?(inner, name) ? "\0" : reader(inner, name)
      "#{on}#{node.safe_navigation? ? "&." : "."}#{node.name}" if on
    end
    private_class_method :reader

    # @rbs node: Prism::Node
    # @rbs name: String
    #: (Prism::Node, String) -> bool
    def self.element?(node, name) = (node.is_a?(Prism::LocalVariableReadNode) || node.is_a?(Prism::ItLocalVariableReadNode)) && node.slice == name
    private_class_method :element?

    # The name of a block's first parameter, where it is a plain one.
    # @rbs block: Prism::BlockNode
    #: (Prism::BlockNode) -> String?
    def self.first_name(block)
      case parameters = block.parameters
      when Prism::ItParametersNode then "it"
      when Prism::NumberedParametersNode then "_1" if parameters.maximum == 1
      when Prism::BlockParametersNode
        first = parameters.parameters&.requireds&.first
        first.name.to_s if first.is_a?(Prism::RequiredParameterNode)
      end
    end
    private_class_method :first_name
  end
end
