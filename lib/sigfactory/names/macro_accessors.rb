# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require "rbs"
require "set"
require_relative "../facts"
require_relative "../parameters"
require_relative "../results"
require_relative "../trees"

module Sigfactory
  # Discovers library macros that define hash-backed singleton reader/writer
  # pairs on subclasses, and infers the union type (plus nil) of each reader
  # from all observed writes when nothing else can reach the backing store or
  # invoke the writer dynamically.
  #
  #   class Desk
  #     def self.keep(*names)
  #       names.each do |name|
  #         define_singleton_method(name) { kept[name] }
  #         define_singleton_method(:"#{name}=") { |value| kept[name] = value }
  #       end
  #     end
  #     def self.kept = @kept ||= {}
  #   end
  #
  # No library class, macro, store, or attribute name is hardcoded. Pure:
  # texts, macro facts, and observed calls in; macro facts or RBS signature
  # text out.
  module MacroAccessors
    # One declared singleton accessor pair on an application class.
    Accessor = Data.define(
      :owner, #: String
      :name, #: String
      :writer, #: String
      :store, #: String
      :base #: String
    )

    # One Action Cable `identified_by` identifier read from booted app facts:
    # the connection class defining the reader/writer pair and the channel
    # classes receiving the reader method.
    CableIdentifier = Data.define(
      :connection, #: String
      :name, #: String
      :writer, #: String
      :channels #: Array[String]
    )

    # Sentinel `LibraryMacro#store` for macros backed by singleton-class
    # `attr_accessor` (an ivar `@<name>`) rather than a Hash reader method.
    IVAR_STORE = "@" #: String

    CONNECTION_BASE = "ActionCable::Connection::Base" #: String
    CHANNEL_BASE = "ActionCable::Channel::Base" #: String

    # Calls that may redefine, invoke, or mutate methods/stores dynamically.
    DYNAMIC = %i[
      eval class_eval module_eval instance_eval instance_exec class_exec module_exec
      define_method define_singleton_method alias_method remove_method undef_method
      instance_variable_get instance_variable_set remove_instance_variable
      const_set const_get remove_const redefine_method redefine_singleton_method
      include prepend extend method public_method singleton_method singleton_class
      instance_method public_instance_method binding using refine fork
      attr attr_reader attr_writer attr_accessor delegate cattr_accessor mattr_accessor alias_attribute
    ].to_set.freeze #: Set[Symbol]

    # Dynamic dispatch calls whose target must be inspected closely.
    SENDS = %i[send public_send __send__ try try!].to_set.freeze #: Set[Symbol]

    # Built-in singleton method names a macro accessor must not collide with.
    RESERVED = (Class.public_instance_methods + Class.private_instance_methods +
                Object.public_instance_methods + Object.private_instance_methods).to_set(&:to_s).freeze #: Set[String]

    # Discover hash-backed singleton accessor macro base classes from library texts.
    # Rejects duplicate definitions, unsafe constructs, and non-self defs in library files.
    # @rbs texts: Hash[String, String]
    #: (Hash[String, String]) -> Array[Facts::LibraryMacro]
    def self.macros(texts)
      trees = {} #: Hash[String, Prism::Node]
      texts.each do |path, source|
        parsed = Trees.of(source)
        return [] unless parsed.success?

        trees[path] = parsed.value
      end

      by_owner = Hash.new { |h, k| h[k] = [] } #: Hash[String, Array[[Prism::ClassNode, Array[String]]]]
      modules_by_name = Hash.new { |h, k| h[k] = [] } #: Hash[String, Array[[Prism::ModuleNode, Array[String]]]]
      trees.each_value do |tree|
        walk_classes(tree, []) do |node, full_name, scope|
          by_owner[full_name] << [node, scope]
        end
        walk_modules(tree, []) do |node, full_name, scope|
          modules_by_name[full_name] << [node, scope]
        end
      end

      found = [] #: Array[Facts::LibraryMacro]
      by_owner.each do |full_name, entries|
        next unless entries.size == 1

        node, scope = entries.first
        next if library_mutates_owner?(trees, node, full_name)

        macro = extract_macro(node, full_name, scope) || extract_attr_macro(node, full_name, scope, modules_by_name, trees)
        found << macro if macro
      end
      found
    end

    # Discover Action Cable `identified_by` identifiers from booted app facts.
    # Reads only the generated instance reader/writer pair on connection
    # subclasses and the matching generated reader on channel subclasses.
    # @rbs facts: Facts
    #: (Facts) -> Array[CableIdentifier]
    def self.cable_identifiers(facts)
      supers = {} #: Hash[String, String]
      facts.namespaces.each do |ns|
        clean = ns.name.delete_prefix("::")
        supers[clean] = ns.superclass.delete_prefix("::") if ns.superclass
      end

      lineage = lambda do |name|
        chain = Set.new #: Set[String]
        cur = name
        while (sup = supers[cur])
          break unless chain.add?(sup)

          cur = sup
        end
        chain
      end #: ^(String) -> Set[String]

      channels = facts.namespaces.select { _1.kind == "class" && lineage.call(_1.name.delete_prefix("::")).include?(CHANNEL_BASE) }
      identifiers = [] #: Array[CableIdentifier]

      facts.namespaces.each do |ns|
        next unless ns.kind == "class"

        conn = ns.name.delete_prefix("::")
        next unless lineage.call(conn).include?(CONNECTION_BASE)

        defined_names = ns.defined_methods.reject(&:singleton).to_set(&:name)
        gen_names = ns.generated_methods.reject(&:singleton).to_set(&:name)
        gen_names.sort.each do |name|
          next if name.end_with?("=")

          writer = "#{name}="
          next unless gen_names.include?(writer)
          next if defined_names.include?(name) || defined_names.include?(writer)

          channel_names = channels.filter_map do |ch|
            ch_gen = ch.generated_methods.reject(&:singleton).to_set(&:name)
            ch_def = ch.defined_methods.reject(&:singleton).to_set(&:name)
            ch.name.delete_prefix("::") if ch_gen.include?(name) && !ch_def.include?(name)
          end.sort
          identifiers << CableIdentifier.new(connection: conn, name:, writer:, channels: channel_names)
        end
      end
      identifiers
    end

    # Infer `T | nil` (or `nil`) for each Action Cable identifier whose writes
    # are all observed cleanly and whose name/owner are not touched by
    # templates, dynamic sends, direct ivar access, or eval.
    # Returns `{ [owner, name] => rbs_type }` for both connection and channels.
    # @rbs identifiers: Array[CableIdentifier]
    # @rbs reached: Array[Parameters::Call]
    # @rbs texts: Hash[String, String]
    # @rbs templates: Array[Facts::Template]
    #: (Array[CableIdentifier], Array[Parameters::Call], Hash[String, String], ?templates: Array[Facts::Template]) -> Hash[[String, String], String]
    def self.cable_types(identifiers, reached, texts, templates: [])
      result = {} #: Hash[[String, String], String]
      return result if identifiers.empty? || texts.empty?

      trees = {} #: Hash[String, Prism::Node]
      texts.each do |path, source|
        parsed = Trees.of(source)
        return result unless parsed.success?

        trees[path] = parsed.value
      end

      all_classes = collect_all_classes(trees)
      blocked_eval_owners = Set[CONNECTION_BASE, CHANNEL_BASE, "Object", "BasicObject", "Module", "Class", "Kernel"]
      identifiers.each do |id|
        blocked_eval_owners << id.connection
        id.channels.each { blocked_eval_owners << _1 }
      end
      return result if cable_eval_present?(trees, blocked_eval_owners)

      identifiers.each do |id|
        next if short_name_ambiguous?(all_classes, id.connection)
        next if owner_aliased?(trees, id.connection)
        next if cable_subclass_exists?(all_classes, id.connection)
        next if identifiers.count { _1.name == id.name } > 1
        next unless declared_by_identified_by?(trees, all_classes, id)
        next if cable_template_touches?(templates, id)
        next if ivar_touched?(trees, "@#{id.name}")
        next if non_plain_write_syntax?(trees, id.writer)
        next if cable_send_or_dynamic?(trees, id)

        inferred = infer_instance_reader_type(id.connection, id.writer, reached, trees, allow_zero: false)
        next unless inferred

        result[[id.connection, id.name]] = inferred
        id.channels.each { |ch| result[[ch, id.name]] = inferred }
      end
      result
    end

    # Discover accessor pairs declared in `texts` by `macros` that are closed
    # to external store access, dynamic sends to the writer/store/macro, and
    # unsafe metaprogramming. Templates only block an accessor whose name,
    # writer, store, or owner they touch.
    # @rbs texts: Hash[String, String]
    # @rbs macros: Array[Facts::LibraryMacro]
    # @rbs templates: Array[Facts::Template]
    #: (Hash[String, String], Array[Facts::LibraryMacro], ?templates: Array[Facts::Template]) -> Array[Accessor]
    def self.declared(texts, macros, templates: [])
      return [] if texts.empty? || macros.empty?

      trees = {} #: Hash[String, Prism::Node]
      texts.each do |path, source|
        parsed = Trees.of(source)
        return [] unless parsed.success?

        trees[path] = parsed.value
      end

      return [] if unsafe_world?(trees)

      all_classes = collect_all_classes(trees)
      all_modules = Hash.new { |h, k| h[k] = [] } #: Hash[String, Array[[Prism::ModuleNode, Array[String]]]]
      trees.each_value do |tree|
        walk_modules(tree, []) { |node, name, scope| all_modules[name] << [node, scope] }
      end
      return [] if ambiguous_short_names?(all_classes)

      macro_map = macros.to_h { [_1.owner.delete_prefix("::"), _1] }
      # Reject if any macro base class (or its backing module) is reopened or shadowed,
      # or if core methods used by attr_accessor macros are redefined.
      short_names = all_classes.keys.to_set { _1.split("::").last.to_s }
      mod_shorts = all_modules.keys.to_set { _1.split("::").last.to_s }
      return [] if macro_map.keys.any? { all_classes.key?(_1) || short_names.include?(_1.split("::").last.to_s) }
      if macros.any? { _1.extra }
        extra_names = macros.filter_map(&:extra)
        return [] if extra_names.any? { all_modules.key?(_1) || mod_shorts.include?(_1.split("::").last.to_s) }
        return [] if core_attr_methods_redefined?(trees)
      end

      subclasses = Set.new #: Set[String]
      all_classes.each_value do |entries|
        entries.each do |node, _|
          sup = const_name(node.superclass)&.delete_prefix("::")
          subclasses << sup if sup
        end
      end

      accessors = [] #: Array[Accessor]
      all_classes.each do |owner, entries|
        next unless entries.size == 1
        next if subclasses.include?(owner)

        klass, scope = entries.first
        sup_raw = const_name(klass.superclass) or next
        # Require unambiguous reference to the macro base class (top-level or leading ::).
        next unless sup_raw.start_with?("::") || scope.empty?

        sup = sup_raw.delete_prefix("::")
        macro = macro_map[sup] or next

        names = parse_macro_class(klass, macro) or next
        # Reject if anything in the texts touches the backing store directly.
        next if macro.store != IVAR_STORE && store_touched?(trees, macro.store)
        # Reject if anything calls the macro outside this class body.
        next if macro_called_elsewhere?(trees, klass, macro.macro)

        names.each do |attr_name|
          writer = "#{attr_name}="
          next if macro.store == IVAR_STORE && ivar_touched?(trees, "@#{attr_name}")
          next if template_mentions?(templates, [attr_name, writer, owner.split("::").last.to_s, *(macro.store == IVAR_STORE ? [] : [macro.store])])
          next if send_targets_or_dynamic?(trees, attr_name, writer, macro.store, macro.macro)
          next if non_plain_write_syntax?(trees, writer)

          accessors << Accessor.new(owner:, name: attr_name, writer:, store: macro.store, base: macro.owner.delete_prefix("::"))
        end
      end
      accessors
    end

    # Build RBS declarations for `accessors` from `reached` calls and AST write
    # counts. An accessor whose writer has any untyped/unmatched/missing call
    # keeps `untyped` (only safe concrete unions are emitted).
    # @rbs accessors: Array[Accessor]
    # @rbs reached: Array[Parameters::Call]
    # @rbs texts: Hash[String, String]
    #: (Array[Accessor], Array[Parameters::Call], Hash[String, String]) -> String
    def self.signatures(accessors, reached, texts)
      return "" if accessors.empty?

      trees = {} #: Hash[String, Prism::Node]
      texts.each do |path, source|
        parsed = Trees.of(source)
        return "" unless parsed.success?

        trees[path] = parsed.value
      end

      lines = [] #: Array[String]
      accessors.group_by(&:owner).sort.each do |owner, items|
        members = [] #: Array[String]
        items.sort_by(&:name).each do |acc|
          inferred = infer_reader_type(acc, reached, trees)
          reader_type = inferred || "untyped"
          members << "  def self.#{acc.name}: () -> #{reader_type}"
          # Always declare the writer as taking untyped during rounds so the
          # checker observes every write's argument type cleanly.
          members << "  def self.#{acc.writer}: (untyped value) -> untyped"
        end
        lines << "class ::#{owner}\n#{members.join("\n")}\nend\n"
      end
      lines.join("\n")
    end

    # Infer the reader's RBS type (`T | nil` or `nil`) for one singleton accessor.
    # @rbs acc: Accessor
    # @rbs reached: Array[Parameters::Call]
    # @rbs trees: Hash[String, Prism::Node]
    #: (Accessor, Array[Parameters::Call], Hash[String, Prism::Node]) -> String?
    def self.infer_reader_type(acc, reached, trees)
      infer_for_receiver("singleton(::#{acc.owner})", acc.writer, reached, trees)
    end
    private_class_method :infer_reader_type

    # Infer the reader's RBS type (`T | nil` or `nil`) for one instance accessor.
    # @rbs owner: String
    # @rbs writer: String
    # @rbs reached: Array[Parameters::Call]
    # @rbs trees: Hash[String, Prism::Node]
    # @rbs allow_zero: bool
    #: (String, String, Array[Parameters::Call], Hash[String, Prism::Node], ?allow_zero: bool) -> String?
    def self.infer_instance_reader_type(owner, writer, reached, trees, allow_zero: true)
      infer_for_receiver("::#{owner}", writer, reached, trees, allow_zero:)
    end
    private_class_method :infer_instance_reader_type

    # @rbs receiver_type: String
    # @rbs writer: String
    # @rbs reached: Array[Parameters::Call]
    # @rbs trees: Hash[String, Prism::Node]
    # @rbs allow_zero: bool
    #: (String, String, Array[Parameters::Call], Hash[String, Prism::Node], ?allow_zero: bool) -> String?
    def self.infer_for_receiver(receiver_type, writer, reached, trees, allow_zero: true)
      expected = count_writer_calls(trees, writer)
      return (allow_zero ? "nil" : nil) if expected.zero?

      matching = reached.select do |call|
        call.name == writer && (call.receiver_type == receiver_type || (call.receiver_type == "self" && call.reached == ["#{receiver_type}##{writer}"]))
      end
      return nil unless matching.size == expected

      arms = Set.new #: Set[String]
      matching.each do |call|
        return nil unless call.kind == "typed" && call.arguments.size == 1 && call.keywords.empty? && call.spread.nil?

        arg_type = call.arguments.first&.last
        return nil if arg_type.nil?
        return nil unless safe_rbs_type?(arg_type)

        parts = Results.arms(arg_type)
        return nil if parts.empty?

        arms.merge(parts)
      end

      return nil if arms.empty?

      arms << "nil"
      sorted = arms.reject { _1 == "nil" }.sort + ["nil"]
      result = sorted.size == 1 ? sorted.fetch(0) : "(#{sorted.join(" | ")})"
      RBS::Parser.parse_type(result, require_eof: true)
      result
    rescue RBS::ParsingError
      nil
    end
    private_class_method :infer_for_receiver

    # Verify `type_str` parses as RBS and contains no nested `untyped`, `top`,
    # `bot`, `void`, `self`, `instance`, `class`, unbound type variables, or
    # internal Sigfactory CurrentAttributes markers.
    # @rbs type_str: String
    #: (String) -> bool
    def self.safe_rbs_type?(type_str)
      return false if type_str.include?("_CurrentHeld_")

      parsed = RBS::Parser.parse_type(type_str, require_eof: true)
      rbs_node_safe?(parsed)
    rescue RBS::ParsingError
      false
    end
    private_class_method :safe_rbs_type?

    # @rbs node: untyped
    #: (untyped) -> bool
    def self.rbs_node_safe?(node)
      case node
      when RBS::Types::Bases::Any, RBS::Types::Bases::Top, RBS::Types::Bases::Bottom,
           RBS::Types::Bases::Void, RBS::Types::Bases::Self, RBS::Types::Bases::Instance,
           RBS::Types::Bases::Class, RBS::Types::Variable
        false
      when RBS::Types::Union, RBS::Types::Intersection, RBS::Types::Tuple
        node.types.all? { rbs_node_safe?(_1) }
      when RBS::Types::Optional
        rbs_node_safe?(node.type)
      when RBS::Types::ClassInstance, RBS::Types::Interface, RBS::Types::Alias
        node.name.absolute? && !node.name.to_s.include?("_CurrentHeld_") && node.args.all? { rbs_node_safe?(_1) }
      when RBS::Types::Record
        node.all_fields.each_value.all? { rbs_node_safe?(_1) }
      when RBS::Types::Bases::Bool, RBS::Types::Bases::Nil, RBS::Types::Literal, RBS::Types::ClassSingleton
        true
      else
        false
      end
    end
    private_class_method :rbs_node_safe?

    # Count all syntactic calls to `writer_name` across `trees`.
    # @rbs trees: Hash[String, Prism::Node]
    # @rbs writer_name: String
    #: (Hash[String, Prism::Node], String) -> Integer
    def self.count_writer_calls(trees, writer_name)
      sym = writer_name.to_sym
      count = 0
      trees.each_value do |tree|
        walk_nodes(tree) do |node|
          count += 1 if node.is_a?(Prism::CallNode) && node.name == sym
          count += 1 if node.is_a?(Prism::CallTargetNode) && node.name == sym
          count += 1 if (node.is_a?(Prism::CallOrWriteNode) || node.is_a?(Prism::CallAndWriteNode) || node.is_a?(Prism::CallOperatorWriteNode)) && node.write_name == sym
        end
      end
      count
    end
    private_class_method :count_writer_calls

    # Whether any library file outside `own_node` mutates `full_name` or uses
    # unsafe metaprogramming that could alter the macro class.
    # @rbs trees: Hash[String, Prism::Node]
    # @rbs own_node: Prism::ClassNode
    # @rbs full_name: String
    #: (Hash[String, Prism::Node], Prism::ClassNode, String) -> bool
    def self.library_mutates_owner?(trees, own_node, full_name)
      short = full_name.split("::").last.to_s
      inside_own = Set.new.compare_by_identity #: Set[Prism::Node]
      walk_nodes(own_node) { |n| inside_own << n }

      trees.each_value do |tree|
        bad = false
        walk_nodes(tree) do |node|
          next if inside_own.include?(node)

          case node
          when Prism::DefNode
            bad = true unless node.receiver.nil? || node.receiver.is_a?(Prism::SelfNode)
            bad = true if %i[singleton_class attr_accessor].include?(node.name)
          when Prism::SingletonClassNode, Prism::AliasMethodNode,
               Prism::ConstantWriteNode, Prism::ConstantPathWriteNode
            bad = true
          when Prism::CallNode
            if %i[class_eval module_eval instance_eval eval define_method define_singleton_method include prepend extend].include?(node.name) &&
               (node.receiver.nil? || const_name(node.receiver)&.delete_prefix("::")&.split("::")&.last == short)
              bad = true
            end
          end
        end
        return true if bad
      end
      false
    end
    private_class_method :library_mutates_owner?

    # Extract a `Facts::LibraryMacro` from a class node, or nil.
    # @rbs klass: Prism::ClassNode
    # @rbs full_name: String
    # @rbs scope: Array[String]
    #: (Prism::ClassNode, String, Array[String]) -> Facts::LibraryMacro?
    def self.extract_macro(klass, full_name, scope)
      if klass.superclass
        sup = const_name(klass.superclass)
        root_ok = sup && (%w[::Object ::BasicObject].include?(sup) || (scope.empty? && %w[Object BasicObject].include?(sup)))
        return nil unless root_ok
      end

      body = klass.body
      return nil unless body.is_a?(Prism::StatementsNode) && body.body.size == 2

      singletons = {} #: Hash[String, Prism::DefNode]
      body.body.each do |stmt|
        return nil unless stmt.is_a?(Prism::DefNode) && stmt.receiver.is_a?(Prism::SelfNode)

        name = stmt.name.to_s
        return nil if singletons.key?(name)

        singletons[name] = stmt
      end
      return nil unless singletons.size == 2

      store_name = find_store_reader(singletons) or return nil
      macro_name = find_macro_method(singletons, store_name) or return nil

      Facts::LibraryMacro.new(owner: full_name, macro: macro_name, store: store_name, extra: nil)
    end
    private_class_method :extract_macro

    # Match `def self.<store> = @<ivar> ||= {}`.
    # @rbs singletons: Hash[String, Prism::DefNode]
    #: (Hash[String, Prism::DefNode]) -> String?
    def self.find_store_reader(singletons)
      found = nil #: String?
      singletons.each do |name, defn|
        next unless no_params?(defn)

        stmt = sole_statement(defn.body) or next
        next unless stmt.is_a?(Prism::InstanceVariableOrWriteNode)
        next unless stmt.value.is_a?(Prism::HashNode) && stmt.value.elements.empty?

        return nil if found

        found = name
      end
      found
    end
    private_class_method :find_store_reader

    # Match:
    #   def self.<macro>(*names)
    #     names.each do |name|
    #       define_singleton_method(name) { <store>[name] }
    #       define_singleton_method(:"#{name}=") { |value| <store>[name] = value }
    #     end
    #   end
    # @rbs singletons: Hash[String, Prism::DefNode]
    # @rbs store_name: String
    #: (Hash[String, Prism::DefNode], String) -> String?
    def self.find_macro_method(singletons, store_name)
      found = nil #: String?
      singletons.each do |name, defn|
        next if name == store_name

        rest_param = single_rest_param(defn) or next
        loop_call = sole_statement(defn.body) or next
        next unless loop_call.is_a?(Prism::CallNode) && loop_call.name == :each && loop_call.arguments.nil?
        next unless local_read?(loop_call.receiver, rest_param)

        block = loop_call.block
        next unless block.is_a?(Prism::BlockNode)

        iter_param = block_single_param(block) or next
        stmts = block.body
        next unless stmts.is_a?(Prism::StatementsNode) && stmts.body.size == 2
        next unless reader_definer?(stmts.body[0], iter_param, store_name)
        next unless writer_definer?(stmts.body[1], iter_param, store_name)

        return nil if found

        found = name
      end
      found
    end
    private_class_method :find_macro_method

    # Match `define_singleton_method(name) { <store>[name] }`.
    # @rbs node: Prism::Node?
    # @rbs iter_param: Symbol
    # @rbs store_name: String
    #: (Prism::Node?, Symbol, String) -> bool
    def self.reader_definer?(node, iter_param, store_name)
      return false unless node.is_a?(Prism::CallNode) && node.name == :define_singleton_method
      return false unless node.receiver.nil? || node.receiver.is_a?(Prism::SelfNode)

      args = node.arguments&.arguments || []
      return false unless args.size == 1 && local_read?(args.first, iter_param)

      block = node.block
      return false unless block.is_a?(Prism::BlockNode) && block.parameters.nil?

      body = sole_statement(block.body) or return false
      return false unless body.is_a?(Prism::CallNode) && body.name == :[] && body.block.nil?
      return false unless store_call?(body.receiver, store_name)

      index_args = body.arguments&.arguments || []
      index_args.size == 1 && local_read?(index_args.first, iter_param)
    end
    private_class_method :reader_definer?

    # Match `define_singleton_method(:"#{name}=") { |value| <store>[name] = value }`.
    # @rbs node: Prism::Node?
    # @rbs iter_param: Symbol
    # @rbs store_name: String
    #: (Prism::Node?, Symbol, String) -> bool
    def self.writer_definer?(node, iter_param, store_name)
      return false unless node.is_a?(Prism::CallNode) && node.name == :define_singleton_method
      return false unless node.receiver.nil? || node.receiver.is_a?(Prism::SelfNode)

      args = node.arguments&.arguments || []
      return false unless args.size == 1 && interpolated_setter?(args.first, iter_param)

      block = node.block
      return false unless block.is_a?(Prism::BlockNode)

      val_param = block_single_param(block) or return false
      body = sole_statement(block.body) or return false
      return false unless body.is_a?(Prism::CallNode) && body.name == :[]= && body.block.nil?
      return false unless store_call?(body.receiver, store_name)

      index_args = body.arguments&.arguments || []
      index_args.size == 2 && local_read?(index_args[0], iter_param) && local_read?(index_args[1], val_param)
    end
    private_class_method :writer_definer?

    # Match `:"#{name}="`.
    # @rbs node: Prism::Node?
    # @rbs iter_param: Symbol
    #: (Prism::Node?, Symbol) -> bool
    def self.interpolated_setter?(node, iter_param)
      return false unless node.is_a?(Prism::InterpolatedSymbolNode) && node.parts.size == 2

      first, second = node.parts
      return false unless first.is_a?(Prism::EmbeddedStatementsNode) && second.is_a?(Prism::StringNode) && second.unescaped == "="

      inner = sole_statement(first.statements)
      local_read?(inner, iter_param)
    end
    private_class_method :interpolated_setter?

    # @rbs node: Prism::Node?
    # @rbs store_name: String
    #: (Prism::Node?, String) -> bool
    def self.store_call?(node, store_name)
      node.is_a?(Prism::CallNode) && node.name.to_s == store_name && node.arguments.nil? && node.block.nil? &&
        (node.receiver.nil? || node.receiver.is_a?(Prism::SelfNode))
    end
    private_class_method :store_call?

    # @rbs trees: Hash[String, Prism::Node]
    #: (Hash[String, Prism::Node]) -> bool
    def self.unsafe_world?(trees)
      trees.each_value do |tree|
        bad = false
        walk_nodes(tree) do |node|
          case node
          when Prism::CallNode
            bad = true if DYNAMIC.include?(node.name)
            bad = true if %i[new define].include?(node.name) && (recv = const_name(node.receiver)&.delete_prefix("::")) && %w[Class Module Struct Data].include?(recv)
          when Prism::AliasMethodNode, Prism::SingletonClassNode,
               Prism::ConstantWriteNode, Prism::ConstantOrWriteNode, Prism::ConstantAndWriteNode,
               Prism::ConstantPathWriteNode, Prism::ConstantPathOrWriteNode, Prism::ConstantPathAndWriteNode,
               Prism::ConstantTargetNode, Prism::ConstantPathTargetNode
            bad = true
          when Prism::DefNode
            bad = true unless node.receiver.nil? || node.receiver.is_a?(Prism::SelfNode)
          end
        end
        return true if bad
      end
      false
    end
    private_class_method :unsafe_world?

    # Reject if any `send`/`public_send`/`__send__`/`try`/`try!` targets the
    # accessor/writer/store/macro, uses a non-literal name, or uses splats/forwarding.
    # @rbs trees: Hash[String, Prism::Node]
    # @rbs attr_name: String
    # @rbs writer: String
    # @rbs store: String
    # @rbs macro_name: String
    #: (Hash[String, Prism::Node], String, String, String, String) -> bool
    def self.send_targets_or_dynamic?(trees, attr_name, writer, store, macro_name)
      blocked = store == IVAR_STORE ? [attr_name, writer, macro_name] : [attr_name, writer, store, macro_name]
      trees.each_value do |tree|
        bad = false
        walk_nodes(tree) do |node|
          next unless node.is_a?(Prism::CallNode) && SENDS.include?(node.name)

          args = node.arguments&.arguments || []
          if args.empty? || args.any? { _1.is_a?(Prism::SplatNode) || _1.is_a?(Prism::ForwardingArgumentsNode) }
            bad = true
            next
          end

          first = args.first
          if first.is_a?(Prism::SymbolNode) || first.is_a?(Prism::StringNode)
            bad = true if blocked.include?(first.unescaped) || DYNAMIC.include?(first.unescaped.to_sym) || SENDS.include?(first.unescaped.to_sym)
          else
            bad = true
          end
        end
        return true if bad
      end
      false
    end
    private_class_method :send_targets_or_dynamic?

    # Reject compound writes (`Now.clerk ||= ...`), multi-assignment targets
    # (`Now.clerk, x = ...`), and symbol-to-proc references (`&:clerk=`).
    # @rbs trees: Hash[String, Prism::Node]
    # @rbs writer: String
    #: (Hash[String, Prism::Node], String) -> bool
    def self.non_plain_write_syntax?(trees, writer)
      writer_sym = writer.to_sym
      trees.each_value do |tree|
        bad = false
        walk_nodes(tree) do |node|
          case node
          when Prism::CallOrWriteNode, Prism::CallAndWriteNode, Prism::CallOperatorWriteNode
            bad = true if node.write_name == writer_sym
          when Prism::CallTargetNode
            bad = true if node.name == writer_sym
          when Prism::BlockArgumentNode
            expr = node.expression
            if !expr.is_a?(Prism::SymbolNode)
              bad = true
            elsif expr.unescaped == writer || DYNAMIC.include?(expr.unescaped.to_sym) || SENDS.include?(expr.unescaped.to_sym)
              bad = true
            end
          end
        end
        return true if bad
      end
      false
    end
    private_class_method :non_plain_write_syntax?

    # @rbs trees: Hash[String, Prism::Node]
    # @rbs store_name: String
    #: (Hash[String, Prism::Node], String) -> bool
    def self.store_touched?(trees, store_name)
      sym = store_name.to_sym
      ivar = :"@#{store_name}"
      trees.each_value do |tree|
        touched = false
        walk_nodes(tree) do |node|
          touched = true if node.is_a?(Prism::CallNode) && node.name == sym
          touched = true if node.is_a?(Prism::DefNode) && node.name == sym
          touched = true if (node.is_a?(Prism::InstanceVariableReadNode) ||
                             node.is_a?(Prism::InstanceVariableWriteNode) ||
                             node.is_a?(Prism::InstanceVariableOrWriteNode) ||
                             node.is_a?(Prism::InstanceVariableAndWriteNode) ||
                             node.is_a?(Prism::InstanceVariableOperatorWriteNode) ||
                             node.is_a?(Prism::InstanceVariableTargetNode)) && node.name == ivar
        end
        return true if touched
      end
      false
    end
    private_class_method :store_touched?

    # @rbs trees: Hash[String, Prism::Node]
    # @rbs klass: Prism::ClassNode
    # @rbs macro_name: String
    #: (Hash[String, Prism::Node], Prism::ClassNode, String) -> bool
    def self.macro_called_elsewhere?(trees, klass, macro_name)
      allowed = Set.new.compare_by_identity #: Set[Prism::Node]
      if klass.body.is_a?(Prism::StatementsNode)
        klass.body.body.each do |stmt|
          allowed << stmt if stmt.is_a?(Prism::CallNode) && stmt.name.to_s == macro_name
        end
      end
      sym = macro_name.to_sym
      trees.each_value do |tree|
        bad = false
        walk_nodes(tree) do |node|
          bad = true if node.is_a?(Prism::CallNode) && node.name == sym && !allowed.include?(node)
          bad = true if node.is_a?(Prism::DefNode) && node.name == sym
        end
        return true if bad
      end
      false
    end
    private_class_method :macro_called_elsewhere?

    # Parse top-level `<macro>(:a, :b, ...)` calls inside `klass`.
    # @rbs klass: Prism::ClassNode
    # @rbs macro: Facts::LibraryMacro
    #: (Prism::ClassNode, Facts::LibraryMacro) -> Array[String]?
    def self.parse_macro_class(klass, macro)
      body = klass.body
      return nil unless body.is_a?(Prism::StatementsNode)

      names = [] #: Array[String]
      body.body.each do |stmt|
        return nil unless stmt.is_a?(Prism::CallNode) && stmt.receiver.nil? && stmt.name.to_s == macro.macro && stmt.block.nil?

        args = stmt.arguments&.arguments || []
        return nil if args.empty?

        args.each do |arg|
          return nil unless arg.is_a?(Prism::SymbolNode)

          name = arg.unescaped
          return nil unless name.match?(/\A[a-z_]\w*\z/)
          return nil if [macro.store, macro.macro].include?(name) || RESERVED.include?(name)

          names << name
        end
      end
      return nil if names.empty? || names.uniq.size != names.size

      names
    end
    private_class_method :parse_macro_class

    # @rbs trees: Hash[String, Prism::Node]
    #: (Hash[String, Prism::Node]) -> Hash[String, Array[[Prism::ClassNode, Array[String]]]]
    def self.collect_all_classes(trees)
      classes = Hash.new { |h, k| h[k] = [] } #: Hash[String, Array[[Prism::ClassNode, Array[String]]]]
      trees.each_value do |tree|
        walk_classes(tree, []) { |node, name, scope| classes[name] << [node, scope] }
      end
      classes
    end
    private_class_method :collect_all_classes

    # @rbs classes: Hash[String, Array[[Prism::ClassNode, Array[String]]]]
    #: (Hash[String, Array[[Prism::ClassNode, Array[String]]]]) -> bool
    def self.ambiguous_short_names?(classes)
      shorts = Set.new #: Set[String]
      classes.each_key do |name|
        short = name.split("::").last.to_s
        return true unless shorts.add?(short)
      end
      false
    end
    private_class_method :ambiguous_short_names?

    # @rbs node: Prism::Node?
    # @rbs param: Symbol
    #: (Prism::Node?, Symbol) -> bool
    def self.local_read?(node, param)
      node.is_a?(Prism::LocalVariableReadNode) && node.name == param
    end
    private_class_method :local_read?

    # @rbs defn: Prism::DefNode
    #: (Prism::DefNode) -> bool
    def self.no_params?(defn)
      params = defn.parameters
      params.nil? || (params.requireds.empty? && params.optionals.empty? && params.rest.nil? &&
                      params.posts.empty? && params.keywords.empty? && params.keyword_rest.nil? && params.block.nil?)
    end
    private_class_method :no_params?

    # @rbs defn: Prism::DefNode
    #: (Prism::DefNode) -> Symbol?
    def self.single_rest_param(defn)
      params = defn.parameters or return nil
      return nil unless params.requireds.empty? && params.optionals.empty? && params.posts.empty? &&
                        params.keywords.empty? && params.keyword_rest.nil? && params.block.nil?

      rest = params.rest
      rest.is_a?(Prism::RestParameterNode) ? rest.name : nil
    end
    private_class_method :single_rest_param

    # @rbs block: Prism::BlockNode
    #: (Prism::BlockNode) -> Symbol?
    def self.block_single_param(block)
      params = block.parameters
      return nil unless params.is_a?(Prism::BlockParametersNode) && params.parameters

      inner = params.parameters
      return nil unless inner.requireds.size == 1 && inner.optionals.empty? && inner.rest.nil? &&
                        inner.posts.empty? && inner.keywords.empty? && inner.keyword_rest.nil? && inner.block.nil?

      req = inner.requireds.first
      req.is_a?(Prism::RequiredParameterNode) ? req.name : nil
    end
    private_class_method :block_single_param

    # @rbs body: Prism::Node?
    #: (Prism::Node?) -> Prism::Node?
    def self.sole_statement(body)
      return nil unless body.is_a?(Prism::StatementsNode) && body.body.size == 1

      body.body.first
    end
    private_class_method :sole_statement

    # @rbs node: Prism::Node?
    #: (Prism::Node?) -> String?
    def self.const_name(node)
      case node
      when Prism::ConstantReadNode
        node.name.to_s
      when Prism::ConstantPathNode
        return nil unless node.parent.nil? || const_name(node.parent)

        node.parent ? "#{const_name(node.parent)}::#{node.name}" : "::#{node.name}"
      end
    end
    private_class_method :const_name

    # Extract a `Facts::LibraryMacro` from a class whose sole statement is
    # `extend <Mod>` where `<Mod>` defines a single method calling
    # `singleton_class.attr_accessor(*names)`.
    # @rbs klass: Prism::ClassNode
    # @rbs full_name: String
    # @rbs scope: Array[String]
    # @rbs modules_by_name: Hash[String, Array[[Prism::ModuleNode, Array[String]]]]
    # @rbs trees: Hash[String, Prism::Node]
    #: (Prism::ClassNode, String, Array[String], Hash[String, Array[[Prism::ModuleNode, Array[String]]]], Hash[String, Prism::Node]) -> Facts::LibraryMacro?
    def self.extract_attr_macro(klass, full_name, scope, modules_by_name, trees)
      if klass.superclass
        sup = const_name(klass.superclass)
        root_ok = sup && (%w[::Object ::BasicObject].include?(sup) || (scope.empty? && %w[Object BasicObject].include?(sup)))
        return nil unless root_ok
      end

      stmt = sole_statement(klass.body) or return nil
      return nil unless stmt.is_a?(Prism::CallNode) && stmt.receiver.nil? && stmt.name == :extend && stmt.block.nil?

      args = stmt.arguments&.arguments || []
      return nil unless args.size == 1

      mod_raw = const_name(args.first) or return nil
      mod_full = mod_raw.start_with?("::") ? mod_raw.delete_prefix("::") : [*scope, mod_raw].join("::")
      entries = modules_by_name[mod_full]
      return nil unless entries.size == 1

      mod_node, = entries.first
      defn = sole_statement(mod_node.body)
      return nil unless defn.is_a?(Prism::DefNode) && defn.receiver.nil?

      rest = single_rest_param(defn) or return nil
      call = sole_statement(defn.body)
      return nil unless call.is_a?(Prism::CallNode) && call.name == :attr_accessor && call.block.nil?
      return nil unless call.receiver.is_a?(Prism::CallNode) && call.receiver.name == :singleton_class &&
                        call.receiver.receiver.nil? && call.receiver.arguments.nil? && call.receiver.block.nil?

      call_args = call.arguments&.arguments || []
      first_arg = call_args.first
      return nil unless call_args.size == 1 && first_arg.is_a?(Prism::SplatNode) &&
                        local_read?(first_arg.expression, rest)

      # Ensure the module is not mixed in elsewhere in the library.
      allowed_ext = stmt
      trees.each_value do |tree|
        other = false
        walk_nodes(tree) do |n|
          next unless n.is_a?(Prism::CallNode) && %i[include prepend extend].include?(n.name) && !n.equal?(allowed_ext)

          other = true if (n.arguments&.arguments || []).any? { const_name(_1)&.delete_prefix("::")&.split("::")&.last == mod_full.split("::").last }
          other = true if const_name(n.receiver)&.delete_prefix("::")&.split("::")&.last == mod_full.split("::").last
        end
        return nil if other
      end

      Facts::LibraryMacro.new(owner: full_name, macro: defn.name.to_s, store: IVAR_STORE, extra: mod_full)
    end
    private_class_method :extract_attr_macro

    # @rbs trees: Hash[String, Prism::Node]
    #: (Hash[String, Prism::Node]) -> bool
    def self.core_attr_methods_redefined?(trees)
      trees.each_value do |tree|
        found = false
        walk_nodes(tree) do |node|
          found = true if node.is_a?(Prism::DefNode) && %i[singleton_class attr_accessor].include?(node.name)
        end
        return true if found
      end
      false
    end
    private_class_method :core_attr_methods_redefined?

    # @rbs classes: Hash[String, Array[[Prism::ClassNode, Array[String]]]]
    # @rbs owner: String
    #: (Hash[String, Array[[Prism::ClassNode, Array[String]]]], String) -> bool
    def self.cable_subclass_exists?(classes, owner)
      short = owner.split("::").last.to_s
      classes.each do |name, entries|
        next if name == owner

        entries.each do |node, _|
          sup = const_name(node.superclass)&.delete_prefix("::") or next
          return true if sup == owner || sup == short
        end
      end
      false
    end
    private_class_method :cable_subclass_exists?

    # Verify the connection class explicitly calls `identified_by :<name>`.
    # @rbs trees: Hash[String, Prism::Node]
    # @rbs classes: Hash[String, Array[[Prism::ClassNode, Array[String]]]]
    # @rbs id: CableIdentifier
    #: (Hash[String, Prism::Node], Hash[String, Array[[Prism::ClassNode, Array[String]]]], CableIdentifier) -> bool
    def self.declared_by_identified_by?(trees, classes, id)
      entries = classes[id.connection]
      return false unless entries.size == 1

      klass, = entries.first
      return false unless klass.body.is_a?(Prism::StatementsNode)

      declared = klass.body.body.any? do |stmt|
        stmt.is_a?(Prism::CallNode) && stmt.receiver.nil? && stmt.name == :identified_by && stmt.block.nil? &&
          (stmt.arguments&.arguments || []).any? { _1.is_a?(Prism::SymbolNode) && _1.unescaped == id.name }
      end
      return false unless declared

      # Also reject `super` inside any def named `id.writer`.
      writer_sym = id.writer.to_sym
      trees.each_value do |tree|
        found = false
        walk_nodes(tree) do |node|
          next unless node.is_a?(Prism::DefNode) && node.name == writer_sym

          walk_nodes(node) { |inner| found = true if inner.is_a?(Prism::SuperNode) || inner.is_a?(Prism::ForwardingSuperNode) }
        end
        return false if found
      end
      true
    end
    private_class_method :declared_by_identified_by?

    # @rbs trees: Hash[String, Prism::Node]
    # @rbs blocked_owners: Set[String]
    #: (Hash[String, Prism::Node], Set[String]) -> bool
    def self.cable_eval_present?(trees, blocked_owners)
      hard = %i[eval const_set redefine_method redefine_singleton_method class_exec module_exec instance_exec].to_set
      block_evals = %i[class_eval module_eval instance_eval].to_set
      blocked_shorts = blocked_owners.to_set { _1.split("::").last.to_s }
      trees.each_value do |tree|
        found = false
        walk_nodes(tree) do |cur|
          next unless cur.is_a?(Prism::CallNode)

          if hard.include?(cur.name)
            found = true
          elsif block_evals.include?(cur.name)
            recv = const_name(cur.receiver)&.delete_prefix("::")
            recv_short = recv&.split("::")&.last.to_s
            safe = cur.arguments.nil? && cur.block.is_a?(Prism::BlockNode) &&
                   !recv.nil? && !blocked_owners.include?(recv) && !blocked_shorts.include?(recv_short)
            found = true unless safe
          end
        end
        return true if found
      end
      false
    end
    private_class_method :cable_eval_present?

    # @rbs trees: Hash[String, Prism::Node]
    # @rbs id: CableIdentifier
    #: (Hash[String, Prism::Node], CableIdentifier) -> bool
    def self.cable_send_or_dynamic?(trees, id)
      blocked = [id.name, id.writer, "@#{id.name}", "identified_by"]
      dynamic_target = %i[
        instance_variable_set instance_variable_get remove_instance_variable
        define_method define_singleton_method alias_method method public_method
        instance_method public_instance_method singleton_method remove_method
        undef_method attr attr_reader attr_writer attr_accessor delegate
      ].to_set
      trees.each_value do |tree|
        bad = false
        walk_nodes(tree) do |node|
          case node
          when Prism::AliasMethodNode
            [node.old_name, node.new_name].each do |side|
              if !side.is_a?(Prism::SymbolNode)
                bad = true
              else
                s = side.unescaped
                bad = true if blocked.include?(s) || DYNAMIC.include?(s.to_sym) || SENDS.include?(s.to_sym)
              end
            end
          when Prism::CallNode
            if SENDS.include?(node.name) || dynamic_target.include?(node.name)
              args = node.arguments&.arguments || []
              if args.empty? || args.any? { _1.is_a?(Prism::SplatNode) || _1.is_a?(Prism::ForwardingArgumentsNode) }
                bad = true
              else
                args.each do |arg|
                  next unless arg.is_a?(Prism::SymbolNode) || arg.is_a?(Prism::StringNode)

                  s = arg.unescaped
                  bad = true if blocked.include?(s) || DYNAMIC.include?(s.to_sym) || SENDS.include?(s.to_sym)
                end
                first_arg = args.first
                bad = true if SENDS.include?(node.name) && !(first_arg.is_a?(Prism::SymbolNode) || first_arg.is_a?(Prism::StringNode))
                bad = true if node.name == :alias_method && args.any? { !(_1.is_a?(Prism::SymbolNode) || _1.is_a?(Prism::StringNode)) }
              end
            end
          end
        end
        return true if bad
      end
      false
    end
    private_class_method :cable_send_or_dynamic?

    # @rbs trees: Hash[String, Prism::Node]
    # @rbs ivar_name: String
    #: (Hash[String, Prism::Node], String) -> bool
    def self.ivar_touched?(trees, ivar_name)
      ivar = ivar_name.to_sym
      trees.each_value do |tree|
        touched = false
        walk_nodes(tree) do |node|
          touched = true if (node.is_a?(Prism::InstanceVariableReadNode) ||
                             node.is_a?(Prism::InstanceVariableWriteNode) ||
                             node.is_a?(Prism::InstanceVariableOrWriteNode) ||
                             node.is_a?(Prism::InstanceVariableAndWriteNode) ||
                             node.is_a?(Prism::InstanceVariableOperatorWriteNode) ||
                             node.is_a?(Prism::InstanceVariableTargetNode)) && node.name == ivar
        end
        return true if touched
      end
      false
    end
    private_class_method :ivar_touched?

    # @rbs templates: Array[Facts::Template]
    # @rbs id: CableIdentifier
    #: (Array[Facts::Template], CableIdentifier) -> bool
    def self.cable_template_touches?(templates, id)
      terms = [id.name, id.writer, id.connection.split("::").last.to_s]
      template_mentions?(templates, terms)
    end
    private_class_method :cable_template_touches?

    # @rbs templates: Array[Facts::Template]
    # @rbs terms: Array[String]
    #: (Array[Facts::Template], Array[String]) -> bool
    def self.template_mentions?(templates, terms)
      return false if templates.empty? || terms.empty?

      escaped = terms.map { |t| t.end_with?("=") ? Regexp.escape(t) : "\\b#{Regexp.escape(t)}\\b" }
      pattern = /(?:#{escaped.join("|")})/
      dyn_pattern = /\b(?:send|public_send|__send__|eval|constantize|try|method|public_method|instance_method|instance_eval|instance_exec|class_eval|class_exec|module_eval|module_exec|instance_variable_set|instance_variable_get|define_method|define_singleton_method|alias_method|const_get|const_set|binding)\b/
      templates.any? do |tpl|
        code = tpl.code
        code.nil? || code.match?(pattern) || code.match?(dyn_pattern)
      end
    end
    private_class_method :template_mentions?

    # @rbs classes: Hash[String, Array[[Prism::ClassNode, Array[String]]]]
    # @rbs name: String
    #: (Hash[String, Array[[Prism::ClassNode, Array[String]]]], String) -> bool
    def self.short_name_ambiguous?(classes, name)
      short = name.delete_prefix("::").split("::").last.to_s
      classes.keys.count { _1.split("::").last.to_s == short } > 1
    end
    private_class_method :short_name_ambiguous?

    # @rbs trees: Hash[String, Prism::Node]
    # @rbs owner: String
    #: (Hash[String, Prism::Node], String) -> bool
    def self.owner_aliased?(trees, owner)
      short = owner.split("::").last.to_s
      trees.each_value do |tree|
        found = false
        walk_nodes(tree) do |cur|
          if cur.is_a?(Prism::MultiWriteNode)
            has_const = (cur.lefts + cur.rights).any? { _1.is_a?(Prism::ConstantTargetNode) || _1.is_a?(Prism::ConstantPathTargetNode) }
            if has_const
              walk_nodes(cur.value) do |v|
                name = const_name(v)&.delete_prefix("::")
                found = true if name == owner || name == short
              end
            end
            next
          end
          val = case cur
                when Prism::ConstantWriteNode, Prism::ConstantOrWriteNode, Prism::ConstantAndWriteNode,
                     Prism::ConstantPathWriteNode, Prism::ConstantPathOrWriteNode, Prism::ConstantPathAndWriteNode
                  cur.value
                end
          name = val && const_name(val)&.delete_prefix("::")
          found = true if name == owner || name == short
        end
        return true if found
      end
      false
    end
    private_class_method :owner_aliased?

    # @rbs node: Prism::Node
    # @rbs nesting: Array[String]
    # @rbs &block: (Prism::ModuleNode, String, Array[String]) -> void
    #: (Prism::Node, Array[String]) { (Prism::ModuleNode, String, Array[String]) -> void } -> void
    def self.walk_modules(node, nesting, &block)
      stack = [[node, nesting]] #: Array[[Prism::Node, Array[String]]]
      until stack.empty?
        item = stack.pop or next
        cur, scope = item
        next_scope = scope
        if cur.is_a?(Prism::ModuleNode)
          name = const_name(cur.constant_path)
          if name
            full = name.start_with?("::") ? name.delete_prefix("::") : [*scope, name].join("::")
            block.call(cur, full, scope)
            next_scope = full.split("::")
          end
        elsif cur.is_a?(Prism::ClassNode)
          name = const_name(cur.constant_path)
          next_scope = name.start_with?("::") ? name.delete_prefix("::").split("::") : [*scope, name] if name
        end
        cur.compact_child_nodes.each { stack << [_1, next_scope] }
      end
    end
    private_class_method :walk_modules

    # @rbs node: Prism::Node
    # @rbs nesting: Array[String]
    # @rbs &block: (Prism::ClassNode, String, Array[String]) -> void
    #: (Prism::Node, Array[String]) { (Prism::ClassNode, String, Array[String]) -> void } -> void
    def self.walk_classes(node, nesting, &block)
      stack = [[node, nesting]] #: Array[[Prism::Node, Array[String]]]
      until stack.empty?
        item = stack.pop or next
        cur, scope = item
        next_scope = scope
        if cur.is_a?(Prism::ClassNode)
          name = const_name(cur.constant_path)
          if name
            full = name.start_with?("::") ? name.delete_prefix("::") : [*scope, name].join("::")
            block.call(cur, full, scope)
            next_scope = full.split("::")
          end
        elsif cur.is_a?(Prism::ModuleNode)
          name = const_name(cur.constant_path)
          next_scope = name.start_with?("::") ? name.delete_prefix("::").split("::") : [*scope, name] if name
        end
        cur.compact_child_nodes.each { stack << [_1, next_scope] }
      end
    end
    private_class_method :walk_classes

    # @rbs node: Prism::Node
    # @rbs &block: (Prism::Node) -> void
    #: (Prism::Node) { (Prism::Node) -> void } -> void
    def self.walk_nodes(node, &block)
      stack = [node] #: Array[Prism::Node]
      until stack.empty?
        cur = stack.pop or next
        block.call(cur)
        stack.concat(cur.compact_child_nodes)
      end
    end
    private_class_method :walk_nodes
  end
end
