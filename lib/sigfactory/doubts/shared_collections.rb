# frozen_string_literal: true
# rbs_inline: enabled

require_relative "../granted"
require "prism"
require "set"
require_relative "collection_flow"
require_relative "../held_lines"
require_relative "../parameters"
require_relative "places"
require_relative "reassigned"
require_relative "../results"
require_relative "../trees"

module Sigfactory
  # Holds the defs that read a constant or a global whose collection some
  # other code may have changed, as `args = ARGV; args << 1` changes what
  # `ARGV.last` gives in every other def. The signatures type such a name by
  # itself, and CollectionFlow follows the names of one def and the variables
  # of one class, so a change under another name stayed unseen.
  #
  # The question is asked of the name: each read of it, in any text, goes
  # only to a listed call, or the name's elements are in doubt everywhere. A
  # name is only its last part, so two constants of one name count as one.
  #
  # It is pure: texts and what the checker said in, the defs and lines out.
  # It knows Prism, and nothing of files or Rails.
  class SharedCollections
    # @rbs @texts: Hash[String, Prism::Node]
    # @rbs @held: HeldLines
    # @rbs @reads: Hash[String, Array[Read]]
    # @rbs @spelled: Set[String]
    # @rbs @known: Set[String]
    # @rbs @nested: Set[String]
    # @rbs @named: Set[Symbol]
    # @rbs @computed: bool

    # One read of a constant or a global: where it is, whether the check
    # reads the text, the call it is the receiver of, the arguments' call it
    # is given to, and the nodes from it outward.
    Read = Data.define(
      :path, #: String
      :line, #: Integer
      :checked, #: bool
      :node, #: Prism::Node
      :above #: Hash[Prism::Node, Prism::Node]
    )

    # The names Ruby gives one list by.
    SAME = { "$*" => "ARGV", "$:" => "$LOAD_PATH", "$-I" => "$LOAD_PATH", "$\"" => "$LOADED_FEATURES" }.freeze #: Hash[String, String]

    # The calls that take elements away or move them, and add none. The ones
    # of WHOLE give the list back.
    REMOVES = %i[shift pop delete delete_at slice! clear delete_if keep_if reject! select! filter! sort! sort_by! uniq! compact! shuffle! reverse! rotate!].freeze #: Array[Symbol]
    WHOLE = REMOVES - %i[shift pop delete delete_at slice!] #: Array[Symbol]

    # The calls that give a method as an object.
    METHODS = %i[method public_method instance_method public_instance_method].freeze #: Array[Symbol]

    # How the checkers name the node of a constant and of a global.
    NAMES = %w[const gvar].freeze #: Array[String]

    # checked are the texts the checker reads, others the rest of the
    # project's code.
    # @rbs checked: Hash[String, String]
    # @rbs others: Hash[String, String]
    #: (Hash[String, String], Hash[String, String]) -> void
    def initialize(checked, others)
      roots = checked.transform_values { Trees.parse(_1).value } #: Hash[String, Prism::Node]
      @held = HeldLines.new(roots)
      @reads = {}
      @spelled = Set.new
      @named = Set.new
      @computed = false
      # Which names hold a collection is the checker's to say, and one that
      # held one in a round holds one.
      @known = Set.new
      @nested = Set.new
      roots.each { |path, root| scan(path, root, true) }
      others.except(*checked.keys).each { |path, text| scan(path, Trees.parse(text).value, false) }
    end

    # The defs that read such a name, each with the reason, and the lines
    # around the reads.
    # @rbs calls: Array[Parameters::Call]
    # @rbs writes: Array[Reassigned::LocalWrite]
    # @rbs assignments: Array[Results::Assignment]
    # @rbs results: Array[Results::Result]
    # @rbs stores: Set[[String, Integer, String]] -- the calls whose every store the checker accepted
    #: (Array[Parameters::Call], Array[Reassigned::LocalWrite], Array[Results::Assignment], Array[Results::Result], Set[[String, Integer, String]]) -> [Hash[[String, Integer], String], Set[[String, Integer]]]
    def affected(calls, writes, assignments, results, stores)
      reasons = {} #: Hash[[String, Integer], String]
      lines = Set.new #: Set[[String, Integer]]
      learn(calls, writes, assignments, results)
      @known.sort.each do |name|
        reads = @reads.fetch(name, [])
        change = change(name, reads, stores)
        next unless change
        next if Granted.ok?("#{change} may change what `#{name}` holds", "holds #{name}")

        reads.each do |read|
          next unless read.checked

          @held.hold(read.path, read.line, lines).each { reasons[[read.path, _1]] ||= "#{change} may change what `#{name}` holds" }
        end
      end
      [reasons, lines]
    end

    private

    # The place that may change what a name holds, nil where none may.
    #: (String, Array[Read], Set[[String, Integer, String]]) -> String?
    def change(name, reads, stores)
      return "a text that spells `#{name}`" if @spelled.include?(name)

      read = reads.find { !kept?(_1, stores, @nested.include?(name)) }
      "#{read.path}:#{read.line}" if read
    end

    #: (Array[Parameters::Call], Array[Reassigned::LocalWrite], Array[Results::Assignment], Array[Results::Result]) -> void
    def learn(calls, writes, assignments, results)
      rows = calls.group_by { [_1.path, _1.line, _1.name] } #: Hash[[String, Integer, String], Array[Parameters::Call]]
      locals = writes.group_by { [_1.path, _1.line, _1.column] } #: Hash[[String, Integer, Integer], Array[Reassigned::LocalWrite]]
      variables = assignments.group_by { [_1.path, _1.line, _1.name] } #: Hash[[String, Integer, String], Array[Results::Assignment]]
      bodies = results.group_by { [_1.path, _1.line] } #: Hash[[String, Integer], Array[Results::Result]]
      @reads.each do |name, reads|
        types = reads.flat_map do |read|
          next [] unless read.checked

          path = read.path
          case (above = read.above[read.node])
          when Prism::CallNode
            # A call names its receiver only by the kind of its node.
            rows.fetch([path, above.location.start_line, above.name.to_s], []).filter_map { _1.receiver_type if NAMES.include?(_1.receiver) }
          when Prism::ArgumentsNode
            call = read.above[above]
            next [] unless call.is_a?(Prism::CallNode)

            rows.fetch([path, call.location.start_line, call.name.to_s], []).flat_map { |row| row.arguments.filter_map { |node, type| type if NAMES.include?(node) } }
          when Prism::LocalVariableWriteNode then locals.fetch([path, above.location.start_line, above.location.start_character_column], []).map(&:type)
          when Prism::InstanceVariableWriteNode then variables.fetch([path, above.location.start_line, above.name.to_s], []).map { _1.type.to_s }
          when Prism::StatementsNode, Prism::DefNode
            fn = above.is_a?(Prism::DefNode) ? above : read.above[above]
            fn.is_a?(Prism::DefNode) ? bodies.fetch([path, fn.location.start_line], []).flat_map { [_1.body.to_s, *_1.returns.map(&:to_s)] } : []
          else []
          end
        end #: Array[String]
        found = types.grep(CollectionFlow::COLLECTION)
        next if found.empty?

        @known << name
        @nested << name if found.any? { _1.match?(CollectionFlow::NESTED) }
      end
    end

    # Whether a read hands the collection to nothing that may change it.
    # @rbs read: Read
    # @rbs stores: Set[[String, Integer, String]]
    # @rbs nested: bool
    #: (Read, Set[[String, Integer, String]], bool) -> bool
    def kept?(read, stores, nested)
      node = read.node
      while (above = read.above[node])
        case above
        when Prism::StatementsNode
          return true unless above.body.last.equal?(node)
        when Prism::ProgramNode, Prism::WhileNode, Prism::UntilNode, Prism::EnsureNode, Prism::EmbeddedStatementsNode, Prism::DefinedNode
          return true
        when Prism::ParenthesesNode, Prism::BeginNode, Prism::ElseNode, Prism::OrNode
          # The value goes on to what is around it.
        when Prism::IfNode, Prism::UnlessNode
          return true if above.predicate.equal?(node)
        when Prism::AndNode
          return true if above.left.equal?(node)
        when Prism::DefNode
          # The callers have it. One outside the project holds to the
          # signature, and one in it is a text that names the method.
          return !@computed && !@named.include?(above.name)
        when Prism::MultiWriteNode, Prism::SplatNode
          return !nested
        when Prism::CallNode
          return false unless above.receiver.equal?(node)
          return Places::COUNTS.include?(above.name) if nested

          back = WHOLE.include?(above.name) || CollectionFlow::PLACE_BACK.include?(above.name)
          if stores.include?([read.path, above.location.start_line, above.name.to_s]) then back = true
          elsif !REMOVES.include?(above.name) && !CollectionFlow::PLACE_READS.include?(above.name) then return false
          end
          return true unless back
        else
          return false
        end
        node = above
      end
      true
    end

    # @rbs path: String
    # @rbs root: Prism::Node
    # @rbs checked: bool
    #: (String, Prism::Node, bool) -> void
    def scan(path, root, checked)
      above = {} #: Hash[Prism::Node, Prism::Node]
      above.compare_by_identity
      nodes = [root] #: Array[Prism::Node]
      nodes.each do |node|
        node.compact_child_nodes.each do |inner|
          above[inner] = node
          nodes << inner
        end
        case node
        when Prism::ConstantReadNode, Prism::ConstantPathNode, Prism::GlobalVariableReadNode
          # The outer part of a path names a namespace.
          next if above[node].is_a?(Prism::ConstantPathNode)

          name = node.is_a?(Prism::ConstantPathNode) ? node.slice.split("::").last.to_s : node.name.to_s
          (@reads[SAME.fetch(name, name)] ||= []) << Read.new(path:, line: node.location.start_line, checked:, node:, above:)
        when Prism::CallNode
          @named << node.name
          # A send may name any method where its text does not say which.
          @computed ||= (CollectionFlow::SENDS + METHODS).include?(node.name) && CollectionFlow.literal_name(node.arguments&.arguments&.first).nil?
        when Prism::SuperNode, Prism::ForwardingSuperNode
          fn = above[node]
          fn = above[fn] until fn.nil? || fn.is_a?(Prism::DefNode)
          fn.is_a?(Prism::DefNode) ? @named << fn.name : @computed = true
        when Prism::AliasGlobalVariableNode
          [node.new_name, node.old_name].each { @spelled << SAME.fetch(_1.slice, _1.slice) }
        when Prism::SymbolNode, Prism::StringNode
          text = node.unescaped
          @named << text.to_sym if text.valid_encoding? && text.match?(/\A\w+[?!=]?\z/)
          @spelled << SAME.fetch(text, text) if text.valid_encoding? && text.match?(/\A(?:[A-Z]\w*|\$.+)\z/)
        when Prism::ConstantOperatorWriteNode, Prism::ConstantOrWriteNode, Prism::GlobalVariableOperatorWriteNode, Prism::GlobalVariableWriteNode,
             Prism::GlobalVariableOrWriteNode, Prism::GlobalVariableTargetNode
          @spelled << SAME.fetch(node.name.to_s, node.name.to_s)
        end
      end
    end
  end
end
