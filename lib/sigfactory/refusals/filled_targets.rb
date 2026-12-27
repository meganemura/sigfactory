# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require_relative "../filtered_lists"

module Sigfactory
  # The names that a list is taken apart by, where the text gives its length:
  #
  #     first, second = create_list(:order, 2)
  #     left, right = Array.new(2) { Queue.new }
  #     open, paid = %w[open paid].map { |state| Order.new(state:) }
  #
  # The checker takes every name for one that may be missing. `edits` writes
  # the list into a local and, behind the assignment, takes each name's own
  # element from it: `first=_filled.fetch(0)`. An element that may be nil
  # stays one, and the checker says what is left of its refusals
  # (LiteralShapes).
  #
  # It is pure: the statements of a body, the methods the checker found for a
  # call, and whether the project defines a method of a name in, the places
  # of the text and what to write there out. It knows Prism and nothing of
  # Steep or files.
  module FilledTargets
    # The lists of FactoryBot, each as long as its second argument says.
    LISTS = %i[create_list build_list build_stubbed_list attributes_for_list].freeze #: Array[Symbol]
    PAIRS = %i[create_pair build_pair build_stubbed_pair attributes_for_pair].freeze #: Array[Symbol]

    # What gives an element for each one.
    MAPS = %i[map collect].freeze #: Array[Symbol]

    NAMES = [*LISTS, *PAIRS, *MAPS, :new, :times].freeze #: Array[Symbol]

    # Whose methods these have to be.
    OWNERS = /\A::(?:FactoryBot\b|Array[.#](?:new|initialize|map|collect)\z|Enumerable#(?:map|collect)\z|Enumerator\b|Integer#times\z|Range#)/ #: Regexp

    LOCAL = "_filled" #: String

    # Follow only unambiguous top-level classes. A second declaration
    # can replace the definition or change which methods are inherited.
    #: (Array[String]) -> Hash[String, Array[Prism::ClassNode]]
    def self.children(texts)
      classes = texts.flat_map do |text|
        next [] unless text.include?("class")

        root = Trees.of(text).value

        root.statements.body.filter_map { _1 if _1.is_a?(Prism::ClassNode) && _1.constant_path.is_a?(Prism::ConstantReadNode) }
      end
      unique = classes.group_by { _1.constant_path.slice }.select { |_, group| group.one? }
      found = {} #: Hash[String, Array[Prism::ClassNode]]
      unique.each_value do |group|
        child = group.fetch(0)
        above = child.superclass
        next unless above.is_a?(Prism::ConstantReadNode) && unique.key?(above.slice)

        (found[above.slice] ||= []) << child
      end
      found
    end

    # An inherited method can run on a child whose singular strategy
    # returns nil. Fetching a slot using the parent's element type would
    # erase that nil. Check only a direct send in an instance method and
    # a subclass whose override is visible in the checked sources.
    #: (Prism::Node, Prism::CallNode, Hash[String, Array[Prism::ClassNode]]) -> bool
    def self.nil_strategy?(program, call, children)
      return false unless program.is_a?(Prism::ProgramNode) && (LISTS.include?(call.name) || PAIRS.include?(call.name))
      return false unless call.receiver.nil? || call.receiver.is_a?(Prism::SelfNode)

      classes = program.statements.body.filter_map { _1 if _1.is_a?(Prism::ClassNode) }
      parent = classes.find { _1.location.start_offset <= call.location.start_offset && _1.location.end_offset >= call.location.end_offset }
      return false unless parent && parent.constant_path.is_a?(Prism::ConstantReadNode)

      body = parent.body
      return false unless body.is_a?(Prism::StatementsNode)
      method = body.body.find { _1.location.start_offset <= call.location.start_offset && _1.location.end_offset >= call.location.end_offset }
      return false unless method.is_a?(Prism::DefNode) && !method.receiver

      strategy = call.name.to_s.sub(/_(list|pair)\z/, "")
      waiting = children.fetch(parent.constant_path.slice, []).dup
      seen = Set.new #: Set[String]
      while (child = waiting.pop)
        next unless seen.add?(child.constant_path.slice)

        statements = child.body
        if statements.is_a?(Prism::StatementsNode)
          own = statements.body.filter_map { _1 if _1.is_a?(Prism::DefNode) && !_1.receiver }
          next if own.any? { _1.name == method.name || _1.name == call.name || _1.name == :send }

          replacements = own.select { _1.name.to_s == strategy }
          result = replacements.first&.body
          return true if replacements.one? && result.is_a?(Prism::StatementsNode) && result.body.one? && result.body.first.is_a?(Prism::NilNode)
        end
        waiting.concat(children.fetch(child.constant_path.slice, []))
      end
      false
    end

    # @rbs body: Prism::StatementsNode
    # @rbs &reached: (Prism::CallNode) -> Array[String]
    #: (Prism::StatementsNode) { (Prism::CallNode) -> Array[String] } -> Array[FilteredLists::place]
    def self.edits(body, &reached)
      # What stands last is the value of the body, and no name is read after.
      found = [] #: Array[FilteredLists::place]
      (body.body[..-2] || []).each do |node|
        next unless node.is_a?(Prism::MultiWriteNode)

        names = [*node.lefts, *node.rights]
        size = length(node.value, &reached) or next
        next unless node.rest.nil? && size >= names.size && names.all?(Prism::LocalVariableTargetNode)

        local = "#{LOCAL}#{node.location.start_offset}"
        fills = names.each_with_index.map { |name, at| ";#{name.slice}=#{local}.fetch(#{at})" }.join
        found << FilteredLists.front(node.value.location, "(#{local}=") << FilteredLists.behind(node.value.location, ")#{fills}")
      end
      found
    end

    # How many elements the value has.
    # @rbs node: Prism::Node
    # @rbs &reached: (Prism::CallNode) -> Array[String]
    #: (Prism::Node) { (Prism::CallNode) -> Array[String] } -> Integer?
    def self.length(node, &reached)
      return unless node.is_a?(Prism::CallNode) && NAMES.include?(node.name) && !node.safe_navigation? && !leaves?(node.block)

      found = reached.call(node)
      return if found.empty? || !found.all?(OWNERS)

      given = node.arguments&.arguments || []
      receiver = node.receiver
      return 2 if PAIRS.include?(node.name)
      return number(given[1]) if LISTS.include?(node.name)
      return (number(given.first) if receiver && %w[Array ::Array].include?(receiver.slice)) if node.name == :new

      counted(receiver) if MAPS.include?(node.name) && given.empty? && node.block && receiver
    end
    private_class_method :length

    # How many elements a list written out has, or a count.
    # @rbs node: Prism::Node
    #: (Prism::Node) -> Integer?
    def self.counted(node)
      case node
      when Prism::ArrayNode then node.elements.size if node.elements.none?(Prism::SplatNode)
      when Prism::ParenthesesNode
        body = node.body
        counted(body.body.first || node) if body.is_a?(Prism::StatementsNode) && body.body.one? && body.body.first != node
      when Prism::RangeNode
        first = number(node.left)
        last = number(node.right)
        (first..last).size.to_i - (node.exclude_end? && first <= last ? 1 : 0) if first && last
      when Prism::CallNode then number(node.receiver) if node.name == :times && node.block.nil?
      end
    end
    private_class_method :counted

    # @rbs node: Prism::Node?
    #: (Prism::Node?) -> Integer?
    def self.number(node) = (node.value if node.is_a?(Prism::IntegerNode))
    private_class_method :number

    # Whether a block may end the call before its last element.
    # @rbs node: Prism::Node?
    #: (Prism::Node?) -> bool
    def self.leaves?(node) = !node.nil? && (node.is_a?(Prism::BreakNode) || node.compact_child_nodes.any? { leaves?(_1) })
    private_class_method :leaves?
  end
end
