# frozen_string_literal: true
# rbs_inline: enabled

require_relative "../diagnosis"
require_relative "../parameters"
require_relative "../trees"

module Sigfactory
  # Rails can keep a number unchanged in a date or datetime attribute.
  # Check the input at the call, leaving all other records' readers alone.
  module CalendarWrites
    WRITERS = %w[[]= write_attribute _write_attribute update_attribute update_attribute! update_column].freeze #: Array[String]
    INCOMPATIBLE = %w[::Integer ::Float ::Symbol bool].freeze #: Array[String]
    TYPES = %w[ActiveRecord::Type::Date ActiveModel::Type::Date ActiveRecord::Type::DateTime ActiveModel::Type::DateTime
               ActiveRecord::AttributeMethods::TimeZoneConversion::TimeZoneConverter].freeze #: Array[String]

    # @rbs files: Hash[String, String]
    # @rbs calls: Array[Parameters::Call]
    # @rbs facts: Facts
    #: (Hash[String, String], Array[Parameters::Call], Facts) -> Array[Diagnostic]
    def self.of(files, calls, facts)
      columns = {} #: Hash[String, Hash[String, String]]
      facts.models.each do |model|
        model.attributes.each do |attr|
          next unless TYPES.include?(attr.type) && %w[::Date ::Time ::ActiveSupport::TimeWithZone].include?(attr.reads.to_s)

          (columns[model.name] ||= {})[attr.name] = attr.reads.to_s
        end
      end
      return [] if columns.empty?

      candidates = calls.select do |call|
        next false unless call.kind == "typed"

        if WRITERS.include?(call.name)
          given = call.arguments.last&.last.to_s
          call.arguments.size == 2 && (INCOMPATIBLE.include?(given) || given == "::Object")
        elsif call.name == "assign_attributes"
          call.keywords.any? { |_, type| INCOMPATIBLE.include?(type) }
        else
          %w[select reselect].include?(call.name) && call.arguments.first&.first == "str"
        end
      end
      candidates.group_by(&:path).flat_map do |path, rows|
        text = files[path] or next []
        places = rows.group_by { [_1.line, _1.name] }
        nodes = Trees.nodes(Trees.parse(text).value).filter_map do |node|
          node if node.is_a?(Prism::CallNode) && places.key?([node.location.start_line, node.name.to_s])
        end
        nodes.group_by { [_1.location.start_line, _1.name.to_s] }.filter_map do |place, matches|
          group = places[place]
          # The checker identifies a send by line and method, not column.
          next unless group && group.size == 1 && matches.size == 1

          check(group.fetch(0), matches.fetch(0), columns)
        end
      end
    end

    # @rbs call: Parameters::Call
    # @rbs node: Prism::CallNode
    # @rbs columns: Hash[String, Hash[String, String]]
    #: (Parameters::Call, Prism::CallNode, Hash[String, Hash[String, String]]) -> Diagnostic?
    def self.check(call, node, columns)
      args = node.arguments&.arguments || []
      type = call.receiver_type.to_s
      if %w[select reselect].include?(call.name)
        owner = type[/\Asingleton\(::([\w:]+)\)\z/, 1] or return
        return unless call.reached == ["::#{owner}.#{call.name}"]

        value = args.first
        return unless value.is_a?(Prism::StringNode)

        key = value.unescaped[/\A\s*[+-]?\d+(?:\.\d+)?\s+AS\s+([a-z_]\w*)\s*\z/i, 1] or return
        action = "projects a number into"
      else
        owner = type[/\A::([\w:]+)\z/, 1] || type[/\A\(::([\w:]+) & ::\1::_Unsaved\)\z/, 1] or return
        if call.name == "assign_attributes"
          # A forwarding method on the unsaved interface can accept an
          # untyped hash even when the model checks every keyword.
          return unless call.reached == ["::#{owner}::_Unsaved#assign_attributes"]

          hash = args.first
          return unless hash.is_a?(Prism::KeywordHashNode)

          hash.elements.each do |pair|
            next unless pair.is_a?(Prism::AssocNode) && (label = pair.key).is_a?(Prism::SymbolNode)

            field = label.unescaped
            given = call.keywords[field]
            next unless INCOMPATIBLE.include?(given.to_s) && (expected = columns.dig(owner, field))

            return diagnostic(call, pair.value, owner, field, expected, "writes #{given} to")
          end
          return
        end
        return unless call.reached.size == 1 && (call.reached.first.to_s.start_with?("::ActiveRecord::") ||
          (call.name == "update_column" && ["::#{owner}#update_column", "::#{owner}::_Record#update_column"].include?(call.reached.first.to_s)))

        name, value = args
        return unless args.size == 2 && value && (name.is_a?(Prism::StringNode) || name.is_a?(Prism::SymbolNode))

        key = name.unescaped
        given = call.arguments[1]&.last
        return if given == "::Object" && !(value.is_a?(Prism::CallNode) && value.name == :new && value.receiver&.slice == "Object")

        action = "writes #{given} to"
      end
      expected = columns.dig(owner, key) or return
      diagnostic(call, value, owner, key, expected, action)
    end

    # @rbs call: Parameters::Call
    # @rbs value: Prism::Node
    # @rbs owner: String
    # @rbs key: String
    # @rbs expected: String
    # @rbs action: String
    #: (Parameters::Call, Prism::Node, String, String, String, String) -> Diagnostic
    def self.diagnostic(call, value, owner, key, expected, action)
      loc = value.location
      Diagnostic.new(path: call.path, line: loc.start_line, column: loc.start_column, severity: "error",
                     id: "Sigfactory::CalendarWrite", message: "#{call.name} #{action} #{owner}##{key}. Rails can return that value instead of #{expected}.",
                     model: nil, kind: nil, name: nil, nil_read: nil, suggestion: nil)
    end
  end
end
