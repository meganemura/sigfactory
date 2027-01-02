# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require "set"
require_relative "../parameters"
require_relative "../receivers"
require_relative "../redefined"
require_relative "../results"
require_relative "../trees"

module Sigfactory
  # Narrows open object-level definers (`define_singleton_method` and `extend`
  # on an expression whose class the AST alone does not name) to the classes
  # that the checker reports for their receivers.
  #
  #   store = Cache.store # typed as ::Store
  #   store.define_singleton_method(:read) { nil }
  #
  # Without the receiver's type, `Redefined` keeps `owners: nil` and clears
  # every class's `read` method. Once the checker reports `::Store`, only
  # `Store`, its known subclasses, its known superclasses, and the modules
  # mixed into them can be answered by that override; unrelated classes such
  # as `Note` keep their `read` methods.
  #
  # Whenever a receiver type is missing, untyped, top, a module, an interface,
  # Object/BasicObject/Kernel/Module/Class, generic, or unknown in the
  # hierarchy, or when a constant in the family is reassigned, a dynamic
  # `const_set` or matching `Class.new(parent)` exists in the scanned texts,
  # or a line mixes literal and indirect definers, the definition stays open
  # (`owners: nil`).
  #
  # It is pure: definitions, observed calls, texts, and hierarchy callbacks
  # in; definitions out. It knows Prism and nothing of the checker or files.
  module ObjectDefiners
    # Receiver types too wide or abstract to narrow an object definer safely.
    WIDE = %w[
      untyped top bot void self instance class
      Object BasicObject Kernel Module Class
      ::Object ::BasicObject ::Kernel ::Module ::Class
    ].to_set.freeze #: Set[String]

    # Facts scanned once from every text (including `apart` files).
    World = Data.define(
      :assigned, #: Set[String]
      :dynamic_const_set, #: bool
      :dynamic_class_new, #: bool
      :class_new_parents, #: Set[String]
      :unknown_parents #: Set[String]
    )

    # Scan `texts` once for constant reassignments, `const_set`, `Class.new(parent)`,
    # and classes with non-constant superclass expressions (e.g. `Struct.new`).
    # @rbs texts: Hash[String, String]
    #: (Hash[String, String]) -> World
    def self.scan_world(texts)
      assigned = Set.new #: Set[String]
      dynamic_const_set = false
      dynamic_class_new = false
      class_new_parents = Set.new #: Set[String]
      unknown_parents = Set.new #: Set[String]

      texts.each_value do |source|
        next unless source.match?(/[A-Z]|const_set|Class\.new/)

        parsed = Trees.of(source)
        next unless parsed.success?

        stack = [[parsed.value, ""]] #: Array[[Prism::Node, String]]
        until stack.empty?
          pair = stack.pop or next
          node, outer = pair
          inner = outer

          case node
          when Prism::ClassNode, Prism::ModuleNode
            name = written_const(node.constant_path)
            inner = qualify(name, outer) if name
            if node.is_a?(Prism::ClassNode) && node.superclass && written_const(node.superclass).nil?
              unknown_parents << inner unless inner.empty?
            end
          when Prism::ConstantWriteNode, Prism::ConstantOrWriteNode, Prism::ConstantTargetNode
            assigned << node.name.to_s
          when Prism::ConstantPathWriteNode, Prism::ConstantPathOrWriteNode
            assigned << node.target.name.to_s
            path = written_const(node.target)
            assigned << path.delete_prefix("::") if path
          when Prism::CallNode
            if node.name == :const_set
              first = node.arguments&.arguments&.first
              if first.is_a?(Prism::SymbolNode) || first.is_a?(Prism::StringNode)
                assigned << first.unescaped
              else
                dynamic_const_set = true
              end
            elsif node.name == :new && %w[Class ::Class].include?(written_const(node.receiver).to_s)
              args = node.arguments&.arguments || []
              unless args.empty?
                parent = written_const(args.first)
                if parent
                  class_new_parents << parent.delete_prefix("::")
                else
                  dynamic_class_new = true
                end
              end
            end
          end

          node.compact_child_nodes.each { stack << [_1, inner] }
        end
      end

      World.new(assigned:, dynamic_const_set:, dynamic_class_new:, class_new_parents:, unknown_parents:)
    end

    # Compute the known complete superclass chain for a class name, or nil if
    # any superclass in the chain is unknown, aliased, or missing a declared
    # superclass.
    # @rbs target: String
    # @rbs hierarchy: Receivers::Hierarchy
    # @rbs root_class: ^(String) -> bool
    # @rbs incomplete: ^(String) -> bool
    #: (String, Receivers::Hierarchy, root_class: ^(String) -> bool, ?incomplete: ^(String) -> bool) -> Array[String]?
    def self.lineage_of(target, hierarchy, root_class:, incomplete: ->(_) { false })
      return nil if incomplete.call(target)
      return hierarchy.lineages.fetch(target) if hierarchy.lineages.key?(target)
      return [] if !hierarchy.parents.key?(target) && root_class.call(target)
      return nil unless hierarchy.parents.key?(target)

      parent = hierarchy.parents[target]
      return nil if parent.nil? && incomplete.call(target)

      ancestors = [] #: Array[String]
      cursor = parent
      while cursor
        return nil if ancestors.include?(cursor) || incomplete.call(cursor)

        ancestors << cursor
        if hierarchy.lineages.key?(cursor)
          ancestors.concat(hierarchy.lineages.fetch(cursor))
          cursor = nil
        elsif hierarchy.parents.key?(cursor)
          cursor = hierarchy.parents[cursor]
        elsif root_class.call(cursor)
          cursor = nil
        else
          return nil
        end
      end
      ancestors
    end

    # Return `definitions` with object-level `define_singleton_method` and
    # `extend` entries narrowed to the concrete receiver families observed by
    # the checker in this round. Returns the same array object when nothing
    # changes.
    # @rbs definitions: Array[Redefined::Definition]
    # @rbs observed: Array[Parameters::Call]
    # @rbs texts: Hash[String, String]
    # @rbs hierarchy: Receivers::Hierarchy
    # @rbs lineage_of: ^(String) -> Array[String]?
    # @rbs world: World?
    # @rbs extra_mixins: Hash[String, Array[String]]
    #: (Array[Redefined::Definition], Array[Parameters::Call], Hash[String, String], hierarchy: Receivers::Hierarchy, lineage_of: ^(String) -> Array[String]?, ?world: World?, ?extra_mixins: Hash[String, Array[String]]) -> Array[Redefined::Definition]
    def self.narrow(definitions, observed, texts, hierarchy:, lineage_of:, world: nil, extra_mixins: {})
      return definitions if observed.empty? || texts.empty?
      return definitions if world&.dynamic_const_set || world&.dynamic_class_new

      by_place = observed.group_by { [_1.path, _1.line, _1.name] }
      by_def_place = definitions.select { open_object_definer?(_1, texts) }.group_by { [_1.path, _1.line, _1.label] }
      return definitions if by_def_place.empty?

      ast_offsets = {} #: Hash[String, Hash[[Integer, String], Set[Integer]]]
      changed = false

      result = definitions.map do |defn|
        next defn unless open_object_definer?(defn, texts)

        call_name = defn.label == Redefined::EXTENDED ? "extend" : "define_singleton_method"
        offsets_map = (ast_offsets[defn.path] ||= call_offsets(texts.fetch(defn.path)))
        offsets = offsets_map[[defn.line, call_name]]
        # Require an exact match between literal AST call nodes, Redefined
        # definitions (rejecting same-line send/alias/redefine forms), and
        # checker-observed calls on this line.
        next defn unless offsets && offsets.include?(defn.offset)
        next defn unless by_def_place.fetch([defn.path, defn.line, defn.label]).size == offsets.size

        calls = by_place[[defn.path, defn.line, call_name]] || []
        next defn unless calls.size == offsets.size

        narrowed = resolve_calls(calls, hierarchy, lineage_of, world, extra_mixins)
        next defn unless narrowed

        owners, singleton = narrowed
        changed = true
        defn.with(owners:, singleton:)
      end

      changed ? result : definitions
    end

    # Map narrowed object-level `define_singleton_method` labels (`"name at path:line"`)
    # to their `[owners, singleton]` bounds for PlainShadows. Only emit a bound
    # when every open `define_singleton_method` definition on that line was narrowed.
    # @rbs original: Array[Redefined::Definition]
    # @rbs narrowed: Array[Redefined::Definition]
    #: (Array[Redefined::Definition], Array[Redefined::Definition]) -> Hash[String, [Array[String], bool?]]
    def self.shadow_bounds(original, narrowed)
      return {} if narrowed.equal?(original)

      grouped = original.zip(narrowed).select do |before, _|
        before.label == "define_singleton_method" && (before.owners.nil? || before.owners.include?(Redefined::OBJECT))
      end.group_by { |before, _| [before.path, before.line] }

      bounds = {} #: Hash[String, [Array[String], bool?]]
      grouped.each do |(path, line), pairs|
        next unless pairs.all? { |before, after| after && !before.equal?(after) && after.owners }

        owners = pairs.flat_map { |_, after| after&.owners || [] }.uniq.sort
        sides = pairs.map { |_, after| after&.singleton }.uniq
        singleton = sides.size == 1 ? sides.first : nil
        bounds["define_singleton_method at #{path}:#{line}"] = [owners, singleton]
      end
      bounds
    end

    # @rbs defn: Redefined::Definition
    # @rbs texts: Hash[String, String]
    #: (Redefined::Definition, Hash[String, String]) -> bool
    def self.open_object_definer?(defn, texts)
      return false unless texts.key?(defn.path)
      return false unless defn.label == "define_singleton_method" || defn.label == Redefined::EXTENDED

      owners = defn.owners
      owners.nil? || owners.include?(Redefined::OBJECT)
    end
    private_class_method :open_object_definer?

    # Record start offsets of literal `define_singleton_method` and `extend`
    # calls per `[line, name]` in a file.
    # @rbs text: String
    #: (String) -> Hash[[Integer, String], Set[Integer]]
    def self.call_offsets(text)
      offsets = {} #: Hash[[Integer, String], Set[Integer]]
      parsed = Trees.of(text)
      return offsets unless parsed.success?

      stack = [parsed.value] #: Array[Prism::Node]
      until stack.empty?
        node = stack.pop
        next unless node

        if node.is_a?(Prism::CallNode) && %i[define_singleton_method extend].include?(node.name)
          key = [node.location.start_line, node.name.to_s] #: [Integer, String]
          (offsets[key] ||= Set.new) << node.location.start_offset
        end
        stack.concat(node.compact_child_nodes)
      end
      offsets
    end
    private_class_method :call_offsets

    # Resolve all calls on the line to a `[owners, singleton]` pair, or nil if
    # any call's receiver type cannot be narrowed soundly.
    # @rbs calls: Array[Parameters::Call]
    # @rbs hierarchy: Receivers::Hierarchy
    # @rbs lineage_of: ^(String) -> Array[String]?
    # @rbs world: World?
    # @rbs extra_mixins: Hash[String, Array[String]]
    #: (Array[Parameters::Call], Receivers::Hierarchy, ^(String) -> Array[String]?, World?, Hash[String, Array[String]]) -> [Array[String], bool?]?
    def self.resolve_calls(calls, hierarchy, lineage_of, world, extra_mixins)
      owners = Set.new #: Set[String]
      sides = Set.new #: Set[bool?]

      calls.each do |call|
        # A call with no explicit receiver reports no reliable receiver_type here.
        return nil if call.receiver.nil? || call.receiver_type.nil?
        return nil if call.kind != "typed"

        arms = Results.arms(call.receiver_type)
        return nil if arms.empty?

        arms.each do |arm|
          resolved = resolve_arm(arm, hierarchy, lineage_of, world, extra_mixins) or return nil
          arm_owners, side = resolved
          owners.merge(arm_owners)
          sides << side
        end
      end

      return nil if owners.empty?

      singleton = sides.size == 1 ? sides.first : nil
      [owners.sort, singleton]
    end
    private_class_method :resolve_calls

    # @rbs arm: String
    # @rbs hierarchy: Receivers::Hierarchy
    # @rbs lineage_of: ^(String) -> Array[String]?
    # @rbs world: World?
    # @rbs extra_mixins: Hash[String, Array[String]]
    #: (String, Receivers::Hierarchy, ^(String) -> Array[String]?, World?, Hash[String, Array[String]]) -> [Array[String], bool?]?
    def self.resolve_arm(arm, hierarchy, lineage_of, world, extra_mixins)
      return nil if WIDE.include?(arm)

      singleton = false #: bool?
      raw = arm
      if (match = arm.match(/\Asingleton\((.+)\)\z/))
        # A class object may answer both singleton methods of its family and
        # instance methods of Class/Module/Object/Kernel, so keep singleton nil.
        singleton = nil
        raw = match[1].to_s
      end
      return nil if WIDE.include?(raw)
      return nil unless raw.match?(/\A(?:::)?[A-Z]\w*(?:::[A-Z]\w*)*\z/)

      name = raw.delete_prefix("::")
      return nil if name.split("::").any? { _1.start_with?("_") }
      return nil if hierarchy.modules.include?(name)

      # Require known complete lineage (all superclasses) so an overridden
      # inherited method is never missed.
      ancestors = lineage_of.call(name) or return nil

      # Include the class itself, its known subclasses, its known ancestors,
      # and every module mixed into any of them (including ruby-class patches).
      family = Set[name] #: Set[String]
      family.merge(ancestors)
      below = Receivers.descendants(hierarchy, name)
      family.merge(below)
      family.merge(Receivers::ROOTS)
      family << "Kernel"
      family.merge(Receivers::OF_CLASSES) if singleton.nil?

      # Expand transitively across mixed-in modules.
      pending = family.to_a
      until pending.empty?
        current = pending.pop
        next unless current

        mixed = hierarchy.mixins.fetch(current, []) + extra_mixins.fetch(current, [])
        mixed.each do |mod|
          pending << mod if family.add?(mod)
        end
      end

      if world
        # If any class in the family is reassigned, used as a parent of a
        # Class.new call, or has an unknown superclass expression, or if any
        # reassigned constant is used as a superclass in the hierarchy, stay open.
        return nil if family.any? { world.unknown_parents.include?(_1) || constant_assigned?(_1, world.assigned) }
        return nil if hierarchy.parents.each_value.any? { _1 && constant_assigned?(_1, world.assigned) }
        return nil if world.class_new_parents.any? { family.include?(_1) || constant_assigned?(_1, world.assigned) }
      end

      [family.to_a, singleton]
    end
    private_class_method :resolve_arm

    # @rbs name: String
    # @rbs assigned: Set[String]
    #: (String, Set[String]) -> bool
    def self.constant_assigned?(name, assigned)
      return false if assigned.empty?
      return true if assigned.include?(name)

      name.split("::").any? { assigned.include?(_1) }
    end
    private_class_method :constant_assigned?

    # @rbs node: Prism::Node?
    #: (Prism::Node?) -> String?
    def self.written_const(node)
      case node
      when Prism::ConstantReadNode
        node.name.to_s
      when Prism::ConstantPathNode
        return nil unless node.parent.nil? || written_const(node.parent)

        node.parent ? "#{written_const(node.parent)}::#{node.name}" : "::#{node.name}"
      end
    end
    private_class_method :written_const

    # @rbs name: String
    # @rbs outer: String
    #: (String, String) -> String
    def self.qualify(name, outer)
      return name.delete_prefix("::") if name.start_with?("::") || outer.empty?

      "#{outer}::#{name}"
    end
    private_class_method :qualify
  end
end
