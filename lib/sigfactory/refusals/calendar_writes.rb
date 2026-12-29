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
          next unless TYPES.include?(attr.type)

          expected = attr.reads.to_s
          id_source = attr.name == model.primary_key || attr.name == model.aliases["id"]
          if id_source
            expected = expected.delete_suffix(" | nil").delete_suffix(" | ::Float").delete_suffix(" | ::Integer")
          end
          next unless %w[::Date ::Time ::ActiveSupport::TimeWithZone].include?(expected)

          # A numeric key cast can retain integers without accepting
          # floats, symbols or booleans. Check each actual input below.
          if id_source && attr.writes.to_s.split(" | ").include?("::Integer")
            expected = "#{expected} | ::Integer"
          end
          (columns[model.name] ||= {})[attr.name] = expected
        end
      end
      return [] if columns.empty?

      candidates = calls.select do |call|
        next false unless call.kind == "typed"

        if WRITERS.include?(call.name)
          given = call.arguments.last&.last.to_s
          call.arguments.size == 2 && (INCOMPATIBLE.include?(given) || given == "::Object")
        elsif %w[assign_attributes attributes=].include?(call.name)
          call.keywords.empty? || call.keywords.any? { |_, type| INCOMPATIBLE.include?(type) }
        elsif call.name == "[]"
          call.reached == ["::ActiveRecord::AttributeMethods#[]"]
        else
          %w[select reselect].include?(call.name) && call.arguments.first&.first == "str"
        end
      end
      candidates.group_by(&:path).flat_map do |path, rows|
        text = files[path] or next []
        places = rows.group_by { [_1.line, _1.name] }
        nodes = Trees.nodes(Trees.parse(text).value).filter_map do |node|
          node if node.is_a?(Prism::CallNode) || node.is_a?(Prism::IndexOrWriteNode) || node.is_a?(Prism::IndexAndWriteNode)
        end
        nodes.group_by { [_1.location.start_line, _1.is_a?(Prism::CallNode) ? _1.name.to_s : "[]"] }.filter_map do |place, matches|
          group = places[place]
          # The checker identifies a send by line and method, not column.
          next unless group && group.size == 1 && matches.size == 1

          check(group.fetch(0), matches.fetch(0), columns)
        end
      end
    end

    # @rbs call: Parameters::Call
    # @rbs node: Prism::CallNode | Prism::IndexOrWriteNode | Prism::IndexAndWriteNode
    # @rbs columns: Hash[String, Hash[String, String]]
    #: (Parameters::Call, Prism::CallNode | Prism::IndexOrWriteNode | Prism::IndexAndWriteNode, Hash[String, Hash[String, String]]) -> Diagnostic?
    def self.check(call, node, columns)
      args = node.arguments&.arguments || []
      type = call.receiver_type.to_s
      if %w[select reselect].include?(call.name)
        owner = type[/\Asingleton\(::([\w:]+)\)\z/, 1] or return
        return unless call.reached == ["::#{owner}.#{call.name}"]

        value = args.first
        return unless value.is_a?(Prism::StringNode)

        key = value.unescaped[/\A\s*[+-]?\d+(?:\.\d+)?\s+AS\s+([a-z_]\w*)\s*\z/i, 1] or return
        # SQLite promotes decimal integer literals outside its signed
        # 64-bit range to floating point before the column cast.
        in_range = value.unescaped.to_i(10).between?(-(2**63), 2**63 - 1)
        given = in_range && !value.unescaped.include?(".") ? "::Integer" : "::Float"
        action = "projects a number into"
      else
        owner = type[/\A::([\w:]+)\z/, 1] || type[/\A\(::([\w:]+) & ::\1::_Unsaved\)\z/, 1] or return
        unless node.is_a?(Prism::CallNode)
          field_name = args.first
          return unless field_name.is_a?(Prism::StringNode) || field_name.is_a?(Prism::SymbolNode)
          return unless node.value.is_a?(Prism::IntegerNode) || node.value.is_a?(Prism::FloatNode)

          field = field_name.unescaped
          expected = columns.dig(owner, field) or return
          return if node.value.is_a?(Prism::IntegerNode) && expected.end_with?(" | ::Integer")

          return diagnostic(call, node.value, owner, field, expected, "can write a number to")
        end
        if %w[assign_attributes attributes=].include?(call.name)
          # A forwarding method on the unsaved interface can accept an
          # untyped hash even when the model checks every keyword.
          return unless call.reached == ["::#{owner}::_Unsaved#assign_attributes"] || call.reached == ["::ActiveModel::AttributeAssignment#attributes="]

          hash = args.first
          return unless hash.is_a?(Prism::KeywordHashNode) || hash.is_a?(Prism::HashNode)

          hash.elements.each do |pair|
            next unless pair.is_a?(Prism::AssocNode)
            label = pair.key
            next unless label.is_a?(Prism::SymbolNode) || label.is_a?(Prism::StringNode)

            field = label.unescaped
            given = call.keywords[field]
            given ||= "::Integer" if pair.value.is_a?(Prism::IntegerNode)
            given ||= "::Float" if pair.value.is_a?(Prism::FloatNode)
            next unless INCOMPATIBLE.include?(given.to_s) && (expected = columns.dig(owner, field))

            next if given == "::Integer" && expected.end_with?(" | ::Integer")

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
      return if given == "::Integer" && expected.end_with?(" | ::Integer")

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
