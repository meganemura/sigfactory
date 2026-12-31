# frozen_string_literal: true
# rbs_inline: enabled

require "prism"

module Sigfactory
  # Which lists and tables under a constant keep the elements of their
  # literal, as `COLORS` does where the texts only write `COLORS[index]`. It
  # is pure: the trees of the app's Ruby texts and the texts of its other
  # code in, the names of such constants out. It knows Prism and nothing of
  # Steep, Rails, or files, and LiteralConstants says what the elements are.
  #
  # The list itself has to stay where it is: code that holds it may add to it,
  # and code that holds a copy with the type of the elements may add another
  # value there, which the checker would refuse. So every place that writes
  # the name must be one of the two forms below, whatever object it is on.
  # - The receiver of a call of READS, or of WALKS with a block. Each gives an
  #   element, a value of its own, or a new list, and hands the list to nobody.
  # - The value of a splat, which copies.
  # One that is not frozen can be reached by its name as well: see `asked`.
  module ConstantElements
    # `to_a` of a list and `to_h` of a table give the receiver itself, and so
    # does `each`: none of them is here.
    READS = %i[[] fetch dig first last sample key include? member? key? has_key? value? has_value? exclude? size length count empty? any? none? all? one?
               index find_index rindex min max sum join keys values values_at slice except invert merge sort uniq compact flatten reverse take drop + - & |].freeze #: Array[Symbol]
    # With no block each of these gives an enumerator, which holds the list.
    WALKS = %i[map collect flat_map filter_map select filter reject find detect find_all partition group_by sort_by min_by max_by sum count index find_index
               any? none? all? one? index_by index_with each_with_object inject reduce to_h].freeze #: Array[Symbol]
    COPIES = %i[reverse sort uniq compact flatten take drop values values_at slice except invert merge + - & |].freeze #: Array[Symbol]
    WRITES = %i[<< push append prepend unshift insert concat replace []= fill store update merge!].freeze #: Array[Symbol]
    # The calls that give the value of a constant by a name, or any object.
    LOOKUPS = %i[const_get constantize safe_constantize each_object].freeze #: Array[Symbol]
    # What the code may call on such a value: a list and a table answer none
    # of these, so the value was a class.
    ON_CLASSES = %i[new name instantiate insert_all insert_all! upsert_all create create! find_by where].freeze #: Array[Symbol]
    SPELLED = /\b(?:#{LOOKUPS.join("|")})\b/ #: Regexp

    # The names that keep their elements. frozen are the names whose every
    # write freezes the literal, answered the calls that a definition of the
    # texts may answer in place of Ruby's.
    # @rbs names: Array[String]
    # @rbs trees: Array[Prism::Node]
    # @rbs texts: Array[String]
    # @rbs frozen: ^(String) -> bool
    # @rbs answered: ^(String) -> bool
    #: (Array[String], Array[Prism::Node], Array[String], frozen: ^(String) -> bool, answered: ^(String) -> bool) -> Array[String]
    def self.kept(names, trees, texts, frozen:, answered:)
      wanted = names.to_set
      return names if wanted.empty?

      moved = Set.new #: Set[String]
      reached = texts.any? { _1.scrub.match?(SPELLED) }
      # A write to a fresh copy may add a different type. Avoid constraining
      # that write when there are no other reads to check against the source.
      copied = Set.new #: Set[String]
      read = Set.new #: Set[String]
      trees.each do |tree|
        writes = Set.new.compare_by_identity #: Set[Prism::Node]
        bodies = Set.new.compare_by_identity #: Set[Prism::Node]
        each_with_parent(tree) do |node, parent|
          if node.is_a?(Prism::StatementsNode) && (parent.is_a?(Prism::ProgramNode) || parent.is_a?(Prism::DefNode))
            bodies << node
          elsif node.is_a?(Prism::CallNode)
            write = parent && bodies.include?(parent) && WRITES.include?(node.name)
            if node.block.nil? && (write || (writes.include?(node) && copy?(node)))
              node.receiver&.then { writes << _1 }
            end
          elsif node.is_a?(Prism::ParenthesesNode) && writes.include?(node)
            body = node.body
            body.body.last&.then { writes << _1 } if body.is_a?(Prism::StatementsNode)
          end

          case node
          when Prism::ConstantReadNode, Prism::ConstantPathNode
            name = node.name.to_s
            next unless wanted.include?(name)

            moved << name unless read?(node, parent, answered)
            (writes.include?(node) ? copied : read) << name
          when Prism::ConstantWriteNode, Prism::ConstantOrWriteNode
            # `OTHER = KINDS = [...]` gives the one list a second name.
            moved << node.name.to_s unless parent.nil? || parent.is_a?(Prism::StatementsNode)
          when Prism::ConstantPathWriteNode, Prism::ConstantPathOrWriteNode
            moved << node.target.name.to_s unless parent.nil? || parent.is_a?(Prism::StatementsNode)
          when Prism::CallNode
            name = (asked(node, parent, answered) if LOOKUPS.include?(node.name)) or next
            name.empty? ? reached = true : moved << name
          # Such a name may be the method that a send runs.
          when Prism::SymbolNode, Prism::StringNode then reached = true if LOOKUPS.include?(node.unescaped.scrub.to_sym)
          end
        end
      end
      moved.merge(copied - read)
      names.reject { |name| moved.include?(name) || (reached && !frozen.call(name)) || texts.any? { _1.scrub.match?(/\b#{name}\b/) } }
    end

    # @rbs node: Prism::Node
    # @rbs parent: Prism::Node?
    #: (Prism::Node, ?Prism::Node?) { (Prism::Node, Prism::Node?) -> void } -> void
    def self.each_with_parent(node, parent = nil, &block)
      block.call(node, parent)
      node.compact_child_nodes.each { each_with_parent(_1, node, &block) }
    end
    private_class_method :each_with_parent

    #: (Prism::CallNode) -> bool
    def self.copy?(call)
      args = call.arguments&.arguments || []
      return true if call.name == :[] && (args.size > 1 || args.first.is_a?(Prism::RangeNode))

      COPIES.include?(call.name) || (%i[first last sample min max].include?(call.name) && !call.arguments.nil?)
    end
    private_class_method :copy?

    # @rbs node: Prism::Node
    # @rbs parent: Prism::Node?
    # @rbs answered: ^(String) -> bool
    #: (Prism::Node, Prism::Node?, ^(String) -> bool) -> bool
    def self.read?(node, parent, answered)
      return true if parent.is_a?(Prism::SplatNode)
      return false unless parent.is_a?(Prism::CallNode) && parent.receiver.equal?(node)
      # Hash#to_h gives the original hash when a forwarded block is absent.
      block = parent.block
      if parent.name == :to_h && block.is_a?(Prism::BlockArgumentNode)
        value = block.expression
        return false unless value.is_a?(Prism::SymbolNode) || value.is_a?(Prism::InterpolatedSymbolNode) || value.is_a?(Prism::LambdaNode)
      end
      # RBS lets a fold with no value to start from give an element alone, so
      # one that gives another value is refused where the elements have a type.
      return false if %i[inject reduce].include?(parent.name) && parent.block && parent.arguments.nil?

      (parent.block ? WALKS + %i[fetch] : READS).include?(parent.name) && !answered.call(parent.name.to_s)
    end
    private_class_method :read?

    # The name that a lookup asks for, "" where the text does not show it, and
    # nil where the code calls on the value what a class alone answers.
    # @rbs node: Prism::CallNode
    # @rbs parent: Prism::Node?
    # @rbs answered: ^(String) -> bool
    #: (Prism::CallNode, Prism::Node?, ^(String) -> bool) -> String?
    def self.asked(node, parent, answered)
      return if parent.is_a?(Prism::CallNode) && parent.receiver.equal?(node) && ON_CLASSES.include?(parent.name) && !answered.call(parent.name.to_s)

      given = node.name == :const_get ? node.arguments&.arguments&.first : node.receiver
      given.is_a?(Prism::StringNode) || given.is_a?(Prism::SymbolNode) ? given.unescaped.scrub.split("::").last.to_s : ""
    end
    private_class_method :asked
  end
end
