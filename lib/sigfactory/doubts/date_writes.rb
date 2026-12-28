# frozen_string_literal: true
# rbs_inline: enabled

require_relative "collection_flow"
require_relative "misread_forms"

module Sigfactory
  # A date or time cast can return an object unchanged, for example the
  # number in a parsed JSON body. Find reads on the record that received
  # the unknown attributes. The reader on other records keeps its type.
  # Pure, given a text, the checker's calls and the names from the facts.
  module DateWrites
    MAKES = %i[new build create create! find_or_initialize_by find_or_create_by find_or_create_by!].freeze #: Array[Symbol]
    FILLS = %i[assign_attributes attributes= update update! update_columns].freeze #: Array[Symbol]
    KEYED = %i[[]= write_attribute _write_attribute update_column update_attribute update_attribute!].freeze #: Array[Symbol]
    SAFE_VALUES = %w[nil ::Date ::DateTime ::Time ::ActiveSupport::TimeWithZone ::String].freeze #: Array[String]
    TEMPORAL = /\b(?:Date|DateTime|Time|TimeWithZone)\b/ #: Regexp

    # @rbs facts: Facts
    #: (Facts) -> Set[String]
    def self.columns(facts)
      facts.models.flat_map do |model|
        model.attributes.select { _1.reads.to_s.match?(TEMPORAL) }.flat_map do |column|
          ["", "::_Record", "::_Unsaved"].map { "::#{model.name}#{_1}##{column.name}" }
        end
      end.to_set
    end

    # @rbs text: String
    # @rbs calls: Array[Parameters::Call]
    # @rbs columns: Set[String]
    #: (String, Array[Parameters::Call], Set[String]) -> NextValues::Found
    def self.scan(text, calls, columns)
      return NextValues::NONE if columns.empty?

      reads = calls.select { |call| call.reached.any? { columns.include?(_1) } }.to_set { [_1.line, _1.name] }
      return NextValues::NONE if reads.empty?

      result = Trees.parse(text)
      return NextValues::NONE unless result.success?

      values = calls.select { KEYED.include?(_1.name.to_sym) || _1.name == "assign_attributes" }.group_by { [_1.line, _1.name] }
      unsafe = Set.new #: Set[Prism::Node]
      scopes = [result.value] #: Array[Prism::Node]
      scopes.each do |scope|
        nodes = [scope] #: Array[Prism::Node]
        nodes.each do |node|
          node.compact_child_nodes.each { |child| NextValues::SCOPES.any? { child.is_a?(_1) } ? scopes << child : nodes << child }
        end
        taps = nodes.filter_map { |call| call if call.is_a?(Prism::CallNode) && call.name == :tap && call.block.is_a?(Prism::BlockNode) }
        names = Set.new #: Set[String]
        keyed = {} #: Hash[String, Set[String]]
        pairs = [] #: Array[[String, String]]
        # In (Order.new(row)).created_at the read starts before the
        # constructor but finishes after it. Process the receiver first.
        nodes.sort_by { _1.location.end_offset }.each do |node|
          case node
          when Prism::LocalVariableWriteNode, Prism::InstanceVariableWriteNode
            pairs << [node.name.to_s, reference(node.value, taps)]
          when Prism::MultiWriteNode
            CollectionFlow.written_targets(node).each do |target, value|
              pairs << [target.name.to_s, reference(value, taps)] if value
            end
          when Prism::IndexOrWriteNode, Prism::IndexAndWriteNode
            key = node.arguments&.arguments&.first
            next unless key.is_a?(Prism::StringNode) || key.is_a?(Prism::SymbolNode)
            next if node.value.is_a?(Prism::NilNode) || node.value.is_a?(Prism::StringNode)

            (keyed[key.unescaped] ||= Set.new) << reference(node.receiver, taps)
          when Prism::CallNode
            if reads.include?([(node.message_loc || node.location).start_line, node.name.to_s])
              target = reference(node.receiver, taps)
              unsafe << node if names.include?(target) || keyed[node.name.to_s]&.include?(target)
            end
            if KEYED.include?(node.name)
              args = node.arguments&.arguments || []
              key = args.first
              next unless args.size == 2 && (key.is_a?(Prism::SymbolNode) || key.is_a?(Prism::StringNode))

              rows = values[[node.location.start_line, node.name.to_s]]
              next if rows && rows.all? { SAFE_VALUES.include?(_1.arguments[1]&.last.to_s) }

              (keyed[key.unescaped] ||= Set.new) << reference(node.receiver, taps)
            elsif %i[assign_attributes attributes=].include?(node.name) && !unknown?(node)
              hash = node.arguments&.arguments&.first
              next unless hash.is_a?(Prism::KeywordHashNode) || hash.is_a?(Prism::HashNode)

              rows = values[[node.location.start_line, node.name.to_s]]
              hash.elements.each do |pair|
                next unless pair.is_a?(Prism::AssocNode)
                key = pair.key
                next unless key.is_a?(Prism::SymbolNode) || key.is_a?(Prism::StringNode)
                next if pair.value.is_a?(Prism::NilNode) || pair.value.is_a?(Prism::StringNode)
                next if rows && rows.all? { SAFE_VALUES.include?(_1.keywords[key.unescaped].to_s) }

                (keyed[key.unescaped] ||= Set.new) << reference(node.receiver, taps)
              end
            elsif FILLS.include?(node.name) && unknown?(node)
              names << reference(node.receiver, taps)
            elsif MAKES.include?(node.name) && unknown?(node)
              names << reference(node, taps)
            else
              next
            end
          else next
          end
          [names, *keyed.values].each do |aliases|
            loop do
              count = aliases.size
              pairs.each { |to, from| aliases << to << from if aliases.include?(from) || aliases.include?(to) }
              break if aliases.size == count
            end
          end
        end
      end
      MisreadForms.gather(result.value) { |node| "it reads a date or time after writing unknown attributes" if unsafe.include?(node) }
    end

    # Two occurrences of Order.new can give different records. Only
    # assignments between them give a reason to follow the same write.
    # @rbs node: Prism::Node?
    # @rbs taps: Array[Prism::CallNode]
    #: (Prism::Node?, Array[Prism::CallNode]) -> String
    def self.reference(node, taps)
      case node
      when nil then "self"
      when Prism::LocalVariableReadNode, Prism::ItLocalVariableReadNode
        # Bind the argument only in its own block. Two consecutive calls
        # can use the same parameter name for different records.
        taps.reverse_each do |tap|
          block = tap.block
          next unless block.is_a?(Prism::BlockNode) && block.location.start_offset < node.location.start_offset && node.location.end_offset <= block.location.end_offset

          name = case params = block.parameters
                 when Prism::NumberedParametersNode then "_1"
                 when Prism::ItParametersNode then "it"
                 when Prism::BlockParametersNode then params.parameters&.requireds&.first&.slice
                 end
          return reference(tap.receiver, taps) if name == node.slice
        end
        node.slice
      when Prism::ParenthesesNode then reference(node.body, taps)
      when Prism::StatementsNode then reference(node.body.last, taps)
      when Prism::LocalVariableWriteNode, Prism::InstanceVariableWriteNode then node.name.to_s
      when Prism::CallNode
        return reference(node.receiver, taps) if %i[itself tap].include?(node.name)

        MAKES.include?(node.name) ? "new at #{node.location.start_offset}" : node.slice
      else node.slice
      end
    end

    # A row passed as a whole or through ** has no list of known values.
    # @rbs call: Prism::CallNode
    #: (Prism::CallNode) -> bool
    def self.unknown?(call)
      value = call.arguments&.arguments&.last
      case value
      when nil, Prism::NilNode then false
      when Prism::KeywordHashNode, Prism::HashNode then value.elements.any?(Prism::AssocSplatNode)
      else true
      end
    end
  end
end
