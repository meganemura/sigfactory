# frozen_string_literal: true
# rbs_inline: enabled

require "prism"

module Sigfactory
  # Where the text hands a value on to a place that may change it, or keep it
  # under another name: a call's argument, another variable, a literal, the
  # end of a block. After that, what the text does to the value under its
  # first name is not all that happens to it.
  #
  # The places that only read are listed, and every other one counts.
  #
  # It is pure: a node with the nodes around it in. It knows Prism and
  # nothing of types, files, or Rails.
  class HandedOn
    # Calls that give back their receiver, or nil.
    SELVES = %i[to_h to_a to_s freeze itself presence update merge! deep_merge! reverse_merge! with_defaults! compact! transform_values! transform_keys! symbolize_keys! stringify_keys! except! select! filter! reject!
                delete_if keep_if replace clear << push append prepend unshift concat].freeze #: Array[Symbol]
    # Calls that give a value of their own that holds nothing of the receiver.
    READS = %i[size length count empty? any? none? all? one? present? blank? nil? ! key? has_key? value? include? member? exclude? == != eql? equal? hash inspect to_json to_query to_param is_a? kind_of? instance_of?
               respond_to? frozen? join keys to_sym start_with? end_with? match? =~ []= store delete].freeze #: Array[Symbol]
    # Calls that give parts of the receiver, or a new Hash or list of them.
    PARTS = %i[[] fetch dig values values_at fetch_values first last sample shift pop min max sum dup clone deep_dup merge deep_merge reverse_merge with_defaults except slice extract! slice! compact
               transform_values transform_keys symbolize_keys stringify_keys with_indifferent_access + - | & uniq sort sort_by reverse rotate flatten take drop invert zip
               each each_pair each_key each_value each_with_index each_with_object each_slice map collect flat_map filter_map index_with index_by select filter reject find detect partition group_by reduce inject
               strip lstrip rstrip chomp downcase upcase capitalize swapcase sub gsub].freeze #: Array[Symbol]
    # Calls that read their arguments, or take the parts of them.
    TAKES = %i[merge deep_merge reverse_merge with_defaults update merge! deep_merge! reverse_merge! with_defaults! + - | & ==].freeze #: Array[Symbol]
    # Calls that change their receiver in place.
    CHANGES = /!\z|\A(?:delete|delete_if|keep_if|shift|pop|clear|replace|concat|<<|push|append|insert|prepend|unshift|store|update|\[\]=)\z/ #: Regexp
    # Calls that make nothing of what their block gives.
    LOOPS = %i[each each_pair each_key each_value each_with_index each_with_object each_entry each_slice each_cons times upto downto step loop tap].freeze #: Array[Symbol]
    # Calls that give what their block gives, or a Hash or a list of it.
    MAKES = %i[map collect flat_map filter_map index_with index_by to_h then yield_self].freeze #: Array[Symbol]

    # @rbs @reads: ^(Prism::CallNode) -> boolish

    # The block says of a call whether it only reads its arguments.
    # @rbs &reads: (Prism::CallNode) -> boolish
    #: () { (Prism::CallNode) -> boolish } -> void
    def initialize(&reads)
      @reads = reads
    end

    # `:whole` where the value at the end of the path is handed on, `:parts`
    # where only what it holds is, and nil where it is only read.
    # @rbs path: Array[Prism::Node]
    #: (Array[Prism::Node]) -> (:whole | :parts)?
    def way(path)
      above = path[0...-1] || []
      node = path.fetch(-1)
      parent = above.last
      case parent
      when Prism::StatementsNode then node.equal?(parent.body.last) ? way(above) : nil
      when Prism::IfNode, Prism::UnlessNode, Prism::CaseNode then node.equal?(parent.predicate) ? nil : way(above)
      when Prism::WhenNode then node.equal?(parent.statements) ? way(above) : nil
      when Prism::ParenthesesNode, Prism::ElseNode, Prism::BeginNode, Prism::RescueNode, Prism::AndNode, Prism::OrNode, Prism::RescueModifierNode, Prism::LocalVariableWriteNode then parent_way(above, parent)
      when Prism::ForNode then node.equal?(parent.collection) ? :parts : nil
      when Prism::SplatNode, Prism::AssocSplatNode then :parts
      when Prism::AssocNode, Prism::ArrayNode, Prism::HashNode, Prism::KeywordHashNode then held(above, parent, node)
      when Prism::CallNode then node.equal?(parent.receiver) ? called(above, parent, node) : :whole
      when Prism::IndexOrWriteNode, Prism::IndexAndWriteNode, Prism::IndexOperatorWriteNode then node.is_a?(Prism::LocalVariableReadNode) && node.equal?(parent.receiver) ? nil : :whole
      when Prism::ArgumentsNode then given(above)
      when Prism::BlockNode then given_by_block(above)
      when nil, Prism::ProgramNode, Prism::DefNode, Prism::ClassNode, Prism::ModuleNode, Prism::SingletonClassNode, Prism::WhileNode, Prism::UntilNode, Prism::EnsureNode, Prism::EmbeddedStatementsNode, Prism::DefinedNode then nil
      else :whole
      end
    end

    private

    # A local takes the value under another name.
    # @rbs above: Array[Prism::Node]
    # @rbs parent: Prism::Node
    #: (Array[Prism::Node], Prism::Node) -> (:whole | :parts)?
    def parent_way(above, parent) = parent.is_a?(Prism::LocalVariableWriteNode) ? :whole : way(above)

    # A literal around the value holds it wherever the literal goes. A key
    # is a text or a Symbol of its own.
    # @rbs above: Array[Prism::Node]
    # @rbs parent: Prism::Node
    # @rbs node: Prism::Node
    #: (Array[Prism::Node], Prism::Node, Prism::Node) -> (:whole | :parts)?
    def held(above, parent, node)
      return if parent.is_a?(Prism::AssocNode) && node.equal?(parent.key)

      way(above) && :whole
    end

    # A change of the local itself is no way out of it. One of what a call
    # or a write gave back, as in `row.merge!(other).delete(:name)`, is not
    # seen as the local's.
    # @rbs above: Array[Prism::Node]
    # @rbs call: Prism::CallNode
    # @rbs node: Prism::Node
    #: (Array[Prism::Node], Prism::CallNode, Prism::Node) -> (:whole | :parts)?
    def called(above, call, node)
      block = call.block
      name = call.name
      return :whole if CHANGES.match?(name) && !node.is_a?(Prism::LocalVariableReadNode)
      return block ? :parts : nil if READS.include?(name)
      return way(above) if SELVES.include?(name)
      return :whole unless PARTS.include?(name)

      after = above[-2]
      changed = after.is_a?(Prism::CallNode) && call.equal?(after.receiver) && !READS.include?(after.name)
      block || changed || way(above) ? :parts : nil
    end

    # @rbs above: Array[Prism::Node]
    #: (Array[Prism::Node]) -> (:whole | :parts)?
    def given_by_block(above)
      call = above[-2]
      return :whole unless call.is_a?(Prism::CallNode)
      return if LOOPS.include?(call.name)

      :whole if !MAKES.include?(call.name) || way(above[0...-1] || [])
    end

    # @rbs above: Array[Prism::Node]
    #: (Array[Prism::Node]) -> (:whole | :parts)?
    def given(above)
      call = above[-2]
      return if call.is_a?(Prism::ReturnNode)
      return :whole unless call.is_a?(Prism::CallNode)
      return if @reads.call(call)

      TAKES.include?(call.name) && (call.receiver.is_a?(Prism::HashNode) || call.receiver.is_a?(Prism::ArrayNode)) ? :parts : :whole
    end
  end
end
