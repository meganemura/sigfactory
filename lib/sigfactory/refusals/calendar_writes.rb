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
        elsif %w[assign_attributes attributes=].include?(call.name)
          call.keywords.empty? || call.keywords.any? { |_, type| INCOMPATIBLE.include?(type) }
        elsif call.name == "[]"
          call.reached == ["::ActiveRecord::AttributeMethods#[]"]
        else
          %w[select reselect].include?(call.name) && call.arguments.first&.first == "str"
        end
      end
      by_path = calls.group_by(&:path)
      candidates.group_by(&:path).flat_map do |path, rows|
        text = files[path] or next []
        places = rows.group_by { [_1.line, _1.name] }
        tree = Trees.parse(text).value
        nodes = Trees.nodes(tree).filter_map do |node|
          node if node.is_a?(Prism::CallNode) || node.is_a?(Prism::IndexOrWriteNode) || node.is_a?(Prism::IndexAndWriteNode)
        end
        answers = by_path.fetch(path).group_by { [_1.line, _1.name] }
        nodes.group_by { [_1.location.start_line, _1.is_a?(Prism::CallNode) ? _1.name.to_s : "[]"] }.filter_map do |place, matches|
          group = places[place]
          # The checker identifies a send by line and method, not column.
          next unless group && group.size == 1 && matches.size == 1

          check(group.fetch(0), matches.fetch(0), columns, facts, tree, answers)
        end
      end
    end

    # Public attribute writes redirect id to the primary key. The low-level
    # writer and column updates instead address a physical column.
    #: (Facts::Model, String, String) -> String?
    def self.destination(model, field, writer)
      return field if writer == "_write_attribute"
      if writer == "update_column"
        return field if %w[update_column update_columns].any? { |name| model.replaced.key?(name) || model.unsaved.defined.key?(name) }

        return model.aliases.fetch(field, field)
      end

      # A compound assignment gives the checker a read, not the setter.
      # Check the full write path before attributing a new redirect to
      # Rails. An override can still forward the original field to super.
      indexed = %w[[]= write_attribute].include?(writer)
      path = if indexed
        writer == "[]=" ? ["[]=", "write_attribute"] : ["write_attribute"]
      elsif field == "id"
        [writer, "id=", "_write_attribute", "public_send"]
      else
        return field
      end
      if %w[assign_attributes attributes=].include?(writer)
        path.concat(%w[sanitize_for_mass_assignment _assign_attributes _assign_attribute])
      end
      return field if path.any? { |name| model.replaced.key?(name) || model.unsaved.defined.key?(name) }

      # Rails also generates a public id= for an explicit alias.
      field = model.aliases.fetch(field, field)
      return field unless field == "id" && model.primary_key

      model.key_attribute&.name
    end

    # A later splat can replace the input before Rails sees the hash.
    # Inspect literal splats only to establish whether a redirect survives.
    #: (Prism::Node, Array[String]) -> bool
    def self.may_replace?(pair, independent)
      if pair.is_a?(Prism::AssocNode)
        key = pair.key
        return true unless key.is_a?(Prism::StringNode) || key.is_a?(Prism::SymbolNode)

        return !independent.include?(key.unescaped.partition("(").first)
      end
      return true unless pair.is_a?(Prism::AssocSplatNode)

      hash = pair.value
      !hash.is_a?(Prism::HashNode) || hash.elements.any? { may_replace?(_1, independent) }
    end

    # Only trust a literal assigned in this straight-line sequence and
    # used solely as a hash splat. An escaped hash can gain date parts.
    #: (Prism::Node, Prism::CallNode, Prism::LocalVariableReadNode) -> Prism::HashNode?
    def self.local_hash(tree, call, read)
      body = Trees.nodes(tree).filter_map { _1 if _1.is_a?(Prism::StatementsNode) }.find { _1.body.include?(call) }&.body or return
      earlier = body.take_while { _1 != call }
      assignment = earlier.filter_map { _1 if _1.is_a?(Prism::LocalVariableWriteNode) }.reverse.find { _1.name == read.name } or return
      hash = assignment.value
      return unless hash.is_a?(Prism::HashNode)
      return unless hash.elements.all? { |pair| pair.is_a?(Prism::AssocNode) && (pair.key.is_a?(Prism::SymbolNode) || pair.key.is_a?(Prism::StringNode)) }

      # A fresh empty literal followed directly by a first splat on a
      # local receiver has no intervening call that can run a closure.
      arg = call.arguments&.arguments&.first
      if earlier.last == assignment && hash.elements.empty? && call.receiver.is_a?(Prism::LocalVariableReadNode) &&
          (arg.is_a?(Prism::HashNode) || arg.is_a?(Prism::KeywordHashNode))
        first = arg.elements.first
        return hash if first.is_a?(Prism::AssocSplatNode) && first.value == read
      end

      # A closure captures the slot, even across reassignment.
      return unless read.depth.zero? && assignment.depth.zero?

      scope = Trees.nodes(tree).reverse_each.find do |node|
        (node.is_a?(Prism::DefNode) || node.is_a?(Prism::ProgramNode)) &&
          node.location.start_offset <= call.location.start_offset && node.location.end_offset >= call.location.end_offset
      end
      return unless scope

      nodes = Trees.nodes(scope)
      # A binding can escape before assignment. Even yield or super
      # could then change the hash without another local read.
      return if nodes.any? { _1.is_a?(Prism::CallNode) && %i[binding eval send __send__ public_send].include?(_1.name) }

      between = earlier.drop_while { _1 != assignment }.drop(1)
      return unless between.all? { _1.is_a?(Prism::CallNode) && %i[attributes= assign_attributes].include?(_1.name) }

      (between + [call]).each do |statement|
        Trees.nodes(statement).each do |node|
          next if node == statement || node.location.start_offset >= read.location.start_offset
          case node
          when Prism::ArgumentsNode, Prism::HashNode, Prism::KeywordHashNode, Prism::AssocNode, Prism::AssocSplatNode,
               Prism::LocalVariableReadNode, Prism::StringNode, Prism::SymbolNode, Prism::IntegerNode, Prism::ConstantReadNode
            next
          when Prism::CallNode
            next if node.name == :now && node.receiver&.slice == "Time" && !node.arguments && !node.block
          end
          return
        end
      end

      splats = nodes.filter_map { _1.value if _1.is_a?(Prism::AssocSplatNode) }
      nodes.each do |node|
        next unless node.is_a?(Prism::LocalVariableReadNode) || node.is_a?(Prism::LocalVariableWriteNode) ||
          node.is_a?(Prism::LocalVariableTargetNode) || node.is_a?(Prism::LocalVariableOrWriteNode) ||
          node.is_a?(Prism::LocalVariableAndWriteNode) || node.is_a?(Prism::LocalVariableOperatorWriteNode)
        next unless node.name == read.name
        return unless node.depth.zero?
        next if node.location.start_offset <= assignment.location.start_offset || node.location.start_offset >= call.location.end_offset
        next if node.is_a?(Prism::LocalVariableReadNode) && splats.include?(node)

        return
      end
      hash
    end

    # Rails defers Hash values until after ordinary writes. An earlier
    # setter for the same column can therefore run after id. Only rely on
    # a call result if the checker identifies the expression uniquely.
    # @rbs!
    #   type answers = Hash[Array[Integer | String], Array[Parameters::Call]]

    #: (Prism::Node, answers) -> bool
    def self.ordinary?(value, answers)
      case value
      when Prism::StringNode, Prism::SymbolNode, Prism::IntegerNode, Prism::FloatNode,
           Prism::NilNode, Prism::TrueNode, Prism::FalseNode, Prism::ArrayNode
        true
      when Prism::CallNode
        found = answers[[value.location.start_line, value.name.to_s]]
        return false unless found && found.size == 1 && found.first&.kind == "typed"

        %w[::Time ::Date ::DateTime ::ActiveSupport::TimeWithZone ::Integer ::Float ::String ::Symbol bool].include?(found.fetch(0).gives.to_s)
      else
        false
      end
    end

    # Replacing a hash value retains the first insertion slot. Rails
    # applies distinct keys in that order, even if both call the same
    # setter. A prior splat may already have inserted this exact key.
    #: (Array[Prism::Node], Prism::StringNode | Prism::SymbolNode, Array[String], Prism::Node, Prism::CallNode, answers) -> bool
    def self.earlier_slot?(pairs, label, independent, tree, call, answers)
      field = label.unescaped
      inserted = false
      pending = pairs.dup
      while (pair = pending.shift)
        if pair.is_a?(Prism::AssocSplatNode)
          nested = pair.value
          nested = local_hash(tree, call, nested) if nested.is_a?(Prism::LocalVariableReadNode)
          return true unless nested.is_a?(Prism::HashNode)

          pending.unshift(*nested.elements)
          next
        end
        if pair.is_a?(Prism::AssocNode)
          key = pair.key
          if key.is_a?(Prism::StringNode) || key.is_a?(Prism::SymbolNode)
            # Rails assigns multipart dates after all ordinary setters.
            name, separator, = key.unescaped.partition("(")
            return true if !separator.empty? && !independent.include?(name)

            if key.class == label.class && key.unescaped == field
              inserted = true
            elsif !independent.include?(key.unescaped) && (inserted || !ordinary?(pair.value, answers))
              return true
            end
            next
          end
        end
        return true
      end
      false
    end

    # @rbs call: Parameters::Call
    # @rbs node: Prism::CallNode | Prism::IndexOrWriteNode | Prism::IndexAndWriteNode
    # @rbs columns: Hash[String, Hash[String, String]]
    #: (Parameters::Call, Prism::CallNode | Prism::IndexOrWriteNode | Prism::IndexAndWriteNode, Hash[String, Hash[String, String]], Facts, Prism::Node, answers) -> Diagnostic?
    def self.check(call, node, columns, facts, tree, answers)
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
        model = facts.model(owner) or return
        unless node.is_a?(Prism::CallNode)
          field_name = args.first
          return unless field_name.is_a?(Prism::StringNode) || field_name.is_a?(Prism::SymbolNode)
          return unless node.value.is_a?(Prism::IntegerNode) || node.value.is_a?(Prism::FloatNode)

          field = destination(model, field_name.unescaped, "[]=") or return
          expected = columns.dig(owner, field) or return
          return diagnostic(call, node.value, owner, field, expected, "can write a number to")
        end
        if %w[assign_attributes attributes=].include?(call.name)
          # A forwarding method on the unsaved interface can accept an
          # untyped hash even when the model checks every keyword.
          return unless call.reached == ["::#{owner}::_Unsaved#assign_attributes"] || call.reached == ["::ActiveModel::AttributeAssignment#attributes="]

          hash = args.first
          return unless hash.is_a?(Prism::KeywordHashNode) || hash.is_a?(Prism::HashNode)

          pairs = hash.elements
          pairs.each_with_index do |pair, index|
            next unless pair.is_a?(Prism::AssocNode)
            label = pair.key
            next unless label.is_a?(Prism::SymbolNode) || label.is_a?(Prism::StringNode)

            field = label.unescaped
            target = destination(model, field, call.name) or next
            if target != field
              # Only independent column writers are safe to ignore.
              # Associations can set foreign keys, attributes= recurses,
              # and a custom setter can write any number of columns.
              independent = model.attributes.map(&:name) - [field, target] - model.aliases.keys
              independent.concat(model.aliases.select { |_, column| independent.include?(column) }.keys)
              independent -= [field, target, "attributes"] + model.associations.map(&:name)
              setters = model.replaced.keys + model.unsaved.defined.keys
              independent.reject! { setters.include?("#{_1}=") }
              next if earlier_slot?(pairs.take(index), label, independent, tree, node, answers)
              next if pairs.drop(index + 1).any? { may_replace?(_1, independent) }
            end

            given = call.keywords[field]
            given ||= "::Integer" if pair.value.is_a?(Prism::IntegerNode)
            given ||= "::Float" if pair.value.is_a?(Prism::FloatNode)
            field = target
            next unless INCOMPATIBLE.include?(given.to_s) && (expected = columns.dig(owner, field))

            return diagnostic(call, pair.value, owner, field, expected, "writes #{given} to")
          end
          return
        end
        return unless call.reached.size == 1 && (call.reached.first.to_s.start_with?("::ActiveRecord::") ||
          (call.name == "update_column" && ["::#{owner}#update_column", "::#{owner}::_Record#update_column"].include?(call.reached.first.to_s)))

        name, value = args
        return unless args.size == 2 && value && (name.is_a?(Prism::StringNode) || name.is_a?(Prism::SymbolNode))

        key = destination(model, name.unescaped, call.name) or return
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
