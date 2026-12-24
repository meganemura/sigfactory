# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require "set"
require_relative "library_objects"

module Sigfactory
  # The reads of a hash that ask the key for `hash` and `eql?` alone, which
  # every object answers. A hash of Ruby's own does more only where it was
  # made with a block, which gets the key. So the hash has to be one that the
  # texts show: a literal, or a constant that every text writes as one. It is
  # pure: the app's texts in, whether a call is such a read out. It knows
  # Prism and nothing of the checker or files.
  class PlainHashes
    # The methods of a hash that look for a key. What `fetch` gives in place
    # of a missing one is another place of the call. With nothing there, it
    # refuses every key that the hash does not hold, so a class could be written.
    READS = %i[[] fetch key? has_key? include? member? dig].to_set.freeze #: Set[Symbol]

    # Methods of a list that give a new hash, made with no block of its own.
    MADE = %i[index_by group_by index_with tally].to_set.freeze #: Set[Symbol]

    # What gives a hash a block after it was made.
    CHANGED = /\bdefault_proc\s*=/ #: Regexp

    # @rbs @names: Set[String]
    # @rbs @lists: Set[String]
    # @rbs @owners: Set[String]
    # @rbs @replaced: ^(Symbol) -> bool

    # @rbs texts: Hash[String, String] -- every text of the app
    # @rbs replaced: ^(Symbol) -> bool -- whether the app may give a name of Ruby's own a method of its own
    #: (Hash[String, String] texts, ^(Symbol) -> bool replaced) -> void
    def initialize(texts, replaced)
      @replaced = replaced
      @names = Set.new
      @lists = Set.new
      @owners = Set.new
      spelled = LibraryObjects.computed(texts)
      return if spelled.nil? || texts.each_value.any? { _1.b.match?(CHANGED) }

      # A constant is known by the last part of its name, on any owner.
      written = Hash.new { |hash, key| hash[key] = [] } #: Hash[String, Array[Prism::node?]]
      texts.each_value do |text|
        text.b.scan(/\b(?:class|module)\s+(?:::)?(?:[A-Z]\w*::)*([A-Z]\w*)/n) { |name,| @owners << name.to_s }
        next unless text.b.match?(/\b[A-Z]\w*\s*(?:\|\||&&)?=|,\s*(?:\w+::)*[A-Z]\w*\s*(?:,|=)/n)

        parsed = Prism.parse(text)
        next unless parsed.success?

        writes(parsed.value).each { |name, value| (written[name] ||= []) << value }
      end
      written = written.except(*spelled.to_a)
      @lists = written.select { |_, all| all.all? { list?(_1) } }.keys.to_set
      @names = written.select { |_, all| all.all? { plain?(_1) } }.keys.to_set
    end

    # Whether a call only looks for its first argument in such a hash.
    #: (Prism::CallNode call) -> bool
    def reads?(call)
      arguments = call.arguments&.arguments || [] #: Array[Prism::node]
      return false unless READS.include?(call.name) && call.block.nil? && !@replaced.call(call.name) && !@replaced.call(:hash)
      return false unless arguments.size == (call.name == :fetch ? 2 : 1)

      hash?(call.receiver)
    end

    private

    #: (Prism::node? node) -> bool
    def hash?(node)
      case node
      when Prism::ConstantReadNode then @names.include?(node.name.to_s)
      when Prism::ConstantPathNode
        # A library may hold a constant of the same name.
        parent = node.parent
        @names.include?(node.name.to_s) && (parent.is_a?(Prism::ConstantReadNode) || parent.is_a?(Prism::ConstantPathNode)) && @owners.include?(parent.name.to_s)
      when Prism::HashNode then true
      when Prism::ParenthesesNode then (body = node.body).is_a?(Prism::StatementsNode) && body.body.one? && hash?(body.body.first)
      else false
      end
    end

    # Each constant that a text writes, with its value where that is one node.
    #: (Prism::node node) -> Array[[String, Prism::node?]]
    def writes(node)
      found = [] #: Array[[String, Prism::node?]]
      queue = [node]
      while (each = queue.pop)
        case each
        when Prism::ConstantWriteNode then found << [each.name.to_s, each.value]
        when Prism::ConstantPathWriteNode then found << [each.target.name.to_s, each.value]
        when Prism::ConstantOrWriteNode, Prism::ConstantAndWriteNode, Prism::ConstantOperatorWriteNode, Prism::ConstantTargetNode, Prism::ConstantPathTargetNode, Prism::ClassNode, Prism::ModuleNode
          found << [each.name.to_s, nil]
        when Prism::ConstantPathOrWriteNode, Prism::ConstantPathAndWriteNode, Prism::ConstantPathOperatorWriteNode
          found << [each.target.name.to_s, nil]
        end
        queue.concat(each.compact_child_nodes)
      end
      found
    end

    # A hash that is written out, or one that a list written out is made to.
    #: (Prism::node? node) -> bool
    def plain?(node)
      return node.elements.all? { _1.is_a?(Prism::AssocNode) } if node.is_a?(Prism::HashNode)
      return false unless node.is_a?(Prism::CallNode)

      frozen?(node) ? plain?(node.receiver) : MADE.include?(node.name) && !@replaced.call(node.name) && list?(node.receiver)
    end

    # A list that is written out, or a constant that every text writes as one.
    #: (Prism::node? node) -> bool
    def list?(node)
      case node
      when Prism::ArrayNode then true
      when Prism::ConstantReadNode, Prism::ConstantPathNode then @lists.include?(node.name.to_s)
      when Prism::CallNode then frozen?(node) && list?(node.receiver)
      else false
      end
    end

    #: (Prism::CallNode node) -> bool
    def frozen?(node) = node.name == :freeze && node.arguments.nil? && !@replaced.call(:freeze)
  end
end
