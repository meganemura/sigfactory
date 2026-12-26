# frozen_string_literal: true
# rbs_inline: enabled

require_relative "misread_forms"

module Sigfactory
  # A date or time cast can return an object unchanged, for example the
  # number in a parsed JSON body. Find reads on the record that received
  # the unknown attributes. The reader on other records keeps its type.
  # Pure, given a text, the checker's calls and the names from the facts.
  module DateWrites
    MAKES = %i[new build create create! find_or_initialize_by find_or_create_by find_or_create_by!].freeze #: Array[Symbol]
    FILLS = %i[assign_attributes attributes= update update! update_columns].freeze #: Array[Symbol]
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

      unsafe = Set.new #: Set[Prism::Node]
      scopes = [result.value] #: Array[Prism::Node]
      scopes.each do |scope|
        nodes = [scope] #: Array[Prism::Node]
        nodes.each do |node|
          node.compact_child_nodes.each { |child| NextValues::SCOPES.any? { child.is_a?(_1) } ? scopes << child : nodes << child }
        end
        names = Set.new #: Set[String]
        pairs = [] #: Array[[String, String]]
        # In (Order.new(row)).created_at the read starts before the
        # constructor but finishes after it. Process the receiver first.
        nodes.sort_by { _1.location.end_offset }.each do |node|
          case node
          when Prism::LocalVariableWriteNode, Prism::InstanceVariableWriteNode
            pairs << [node.name.to_s, reference(node.value)]
          when Prism::CallNode
            if reads.include?([(node.message_loc || node.location).start_line, node.name.to_s])
              unsafe << node if names.include?(reference(node.receiver))
            end
            if FILLS.include?(node.name) && unknown?(node)
              names << reference(node.receiver)
            elsif MAKES.include?(node.name) && unknown?(node)
              names << reference(node)
            else
              next
            end
          else next
          end
          loop do
            count = names.size
            pairs.each { |to, from| names << to << from if names.include?(from) || names.include?(to) }
            break if names.size == count
          end
        end
      end
      MisreadForms.gather(result.value) { |node| "it reads a date or time after writing unknown attributes" if unsafe.include?(node) }
    end

    # Two occurrences of Order.new can give different records. Only
    # assignments between them give a reason to follow the same write.
    # @rbs node: Prism::Node?
    #: (Prism::Node?) -> String
    def self.reference(node)
      case node
      when nil then "self"
      when Prism::ParenthesesNode then reference(node.body)
      when Prism::StatementsNode then reference(node.body.last)
      when Prism::LocalVariableWriteNode, Prism::InstanceVariableWriteNode then node.name.to_s
      when Prism::CallNode
        return reference(node.receiver) if %i[itself tap].include?(node.name)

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
