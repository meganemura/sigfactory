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
      :unknown_parents, #: Set[String]
      :rebinds_block_self, #: Set[Symbol]
      :overridden_type_tests, #: bool
      :array_mutated, #: bool
      :binding_escapes, #: bool
      :defs_by_name #: Hash[Symbol, Array[Prism::DefNode]]
    )

    BLOCK_REBINDERS = %i[
      instance_exec instance_eval class_exec class_eval module_exec module_eval
      define_method define_singleton_method
    ].to_set.freeze #: Set[Symbol]

    TYPE_TEST_METHODS = %i[
      is_a? kind_of? instance_of? === class nil? respond_to? deconstruct
      deconstruct_keys equal? eql? ==
    ].to_set.freeze #: Set[Symbol]

    COLLECTION_MUTATORS = %i[
      replace []= concat << push unshift insert fill map! collect! compact!
      flatten! slice! delete clear append prepend pop shift rotate! reverse!
      sort! shuffle! merge! update store delete_at uniq! select! reject!
      delete_if keep_if transform_values! transform_keys! yield
    ].to_set.freeze #: Set[Symbol]

    COLLECTION_READERS = %i[
      [] first last sample fetch at pop shift values values_at take slice
      dig max min minmax assoc rassoc bsearch find detect drop reverse dup
      clone fetch_values next peek
    ].to_set.freeze #: Set[Symbol]

    # Scan `texts` once for constant reassignments, `const_set`, `Class.new(parent)`,
    # classes with non-constant superclass expressions (e.g. `Struct.new`),
    # block-self rebinding methods, overridden type-test predicates, collection
    # mutations, and `local_variable_set` / `binding` / `eval`.
    # @rbs texts: Hash[String, String]
    #: (Hash[String, String]) -> World
    def self.scan_world(texts)
      assigned = Set.new #: Set[String]
      dynamic_const_set = false
      dynamic_class_new = false
      class_new_parents = Set.new #: Set[String]
      unknown_parents = Set.new #: Set[String]
      overridden_type_tests = false
      array_mutated = false
      binding_escapes = false
      defs_by_name = Hash.new { |h, k| h[k] = [] } #: Hash[Symbol, Array[Prism::DefNode]]
      block_storing_defs = Set.new #: Set[Symbol]
      rebind_call_seen = false

      texts.each_value do |source|
        parsed = Trees.of(source)
        next unless parsed.success?

        stack = [[parsed.value, "", nil]] #: Array[[Prism::Node, String, Prism::DefNode?]]
        until stack.empty?
          triple = stack.pop or next
          node, outer, cur_def = triple
          inner = outer
          next_def = cur_def

          case node
          when Prism::DefNode
            next_def = node
            defs_by_name[node.name] << node
            overridden_type_tests = true if TYPE_TEST_METHODS.include?(node.name)
            block_storing_defs << node.name if node.parameters&.block
          when Prism::AliasMethodNode
            old_n = node.old_name.is_a?(Prism::SymbolNode) ? node.old_name.unescaped.to_sym : nil
            new_n = node.new_name.is_a?(Prism::SymbolNode) ? node.new_name.unescaped.to_sym : nil
            overridden_type_tests = true if old_n.nil? || new_n.nil? || TYPE_TEST_METHODS.include?(old_n) || TYPE_TEST_METHODS.include?(new_n)
          when Prism::ClassNode, Prism::ModuleNode
            name = written_const(node.constant_path)
            inner = qualify(name, outer) if name
            if node.is_a?(Prism::ClassNode) && node.superclass && written_const(node.superclass).nil?
              unknown_parents << inner unless inner.empty?
            end
          when Prism::ConstantWriteNode, Prism::ConstantOrWriteNode, Prism::ConstantTargetNode
            assigned << node.name.to_s
            dynamic_class_new = true if !node.is_a?(Prism::ConstantTargetNode) && %w[Class ::Class].include?(written_const(node.value).to_s)
          when Prism::ConstantPathWriteNode, Prism::ConstantPathOrWriteNode
            assigned << node.target.name.to_s
            path = written_const(node.target)
            assigned << path.delete_prefix("::") if path
          when Prism::LocalVariableWriteNode
            dynamic_class_new = true if %w[Class ::Class].include?(written_const(node.value).to_s)
          when Prism::CallNode
            array_mutated = true if COLLECTION_MUTATORS.include?(node.name)
            binding_escapes = true if %i[local_variable_set binding eval].include?(node.name)
            if cur_def && (node.name == :block_given? || (node.name == :new && %w[Proc ::Proc].include?(written_const(node.receiver).to_s)))
              block_storing_defs << cur_def.name
            end
            if BLOCK_REBINDERS.include?(node.name)
              args = node.arguments&.arguments || []
              if node.block.is_a?(Prism::BlockArgumentNode) ||
                 args.any? { !_1.is_a?(Prism::SymbolNode) && !_1.is_a?(Prism::StringNode) }
                rebind_call_seen = true
              end
            end
            if %i[send public_send __send__].include?(node.name)
              args = node.arguments&.arguments || []
              first = args.first
              if first.is_a?(Prism::SymbolNode) || first.is_a?(Prism::StringNode)
                sym = first.unescaped.to_sym
                binding_escapes = true if %i[local_variable_set binding eval].include?(sym)
                dynamic_const_set = true if sym == :const_set
                rebind_call_seen = true if BLOCK_REBINDERS.include?(sym)
                if %i[define_method define_singleton_method alias_method].include?(sym)
                  rest = args.drop(1)
                  if rest.empty? || rest.any? { !_1.is_a?(Prism::SymbolNode) && !_1.is_a?(Prism::StringNode) } ||
                     rest.any? { (_1.is_a?(Prism::SymbolNode) || _1.is_a?(Prism::StringNode)) && TYPE_TEST_METHODS.include?(_1.unescaped.to_sym) }
                    overridden_type_tests = true
                  end
                end
              else
                binding_escapes = true
                dynamic_const_set = true
                rebind_call_seen = true
                overridden_type_tests = true
              end
            end
            if %i[define_method define_singleton_method alias_method].include?(node.name)
              args = node.arguments&.arguments || []
              first = args.first
              if !(first.is_a?(Prism::SymbolNode) || first.is_a?(Prism::StringNode))
                overridden_type_tests = true
              else
                args.each do |arg|
                  if arg.is_a?(Prism::SymbolNode) || arg.is_a?(Prism::StringNode)
                    overridden_type_tests = true if TYPE_TEST_METHODS.include?(arg.unescaped.to_sym)
                  end
                end
              end
            end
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

          node.compact_child_nodes.each { stack << [_1, inner, next_def] }
        end
      end

      rebinds_block_self = rebind_call_seen ? block_storing_defs : Set.new #: Set[Symbol]
      World.new(
        assigned:,
        dynamic_const_set:,
        dynamic_class_new:,
        class_new_parents:,
        unknown_parents:,
        rebinds_block_self:,
        overridden_type_tests:,
        array_mutated:,
        binding_escapes:,
        defs_by_name:
      )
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
    # @rbs replaced: Array[Redefined::Definition]
    # @rbs doubted: Set[[String, Integer]]
    #: (Array[Redefined::Definition], Array[Parameters::Call], Hash[String, String], hierarchy: Receivers::Hierarchy, lineage_of: ^(String) -> Array[String]?, ?world: World?, ?extra_mixins: Hash[String, Array[String]], ?replaced: Array[Redefined::Definition], ?doubted: Set[[String, Integer]]) -> Array[Redefined::Definition]
    def self.narrow(definitions, observed, texts, hierarchy:, lineage_of:, world: nil, extra_mixins: {}, replaced: [], doubted: Set.new)
      return definitions if observed.empty? || texts.empty?
      return definitions if world&.dynamic_const_set || world&.dynamic_class_new

      by_place = observed.group_by { [_1.path, _1.line, _1.name] }
      by_def_place = definitions.select { open_object_definer?(_1, texts) }.group_by { [_1.path, _1.line, _1.label] }
      return definitions if by_def_place.empty?

      ast_offsets = {} #: Hash[String, Hash[[Integer, String], Set[Integer]]]
      ast_contexts = {} #: Hash[String, Hash[Integer, Context]]
      replaced_names = Set.new #: Set[String]
      replaced_patterns = [] #: Array[Regexp]
      replaced_open = false
      replaced.each do |r|
        next if r.def

        if r.names.nil?
          replaced_open = true
        else
          r.names.each do |entry|
            if entry.is_a?(Regexp)
              replaced_patterns << entry
            else
              replaced_names << entry
            end
          end
        end
      end
      changed = false

      result = definitions.map do |defn|
        next defn unless open_object_definer?(defn, texts)
        next defn if doubted.include?([defn.path, defn.line])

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

        ctx_map = (ast_contexts[defn.path] ||= call_contexts(texts.fetch(defn.path)))
        ctx = ctx_map[defn.offset]
        next defn unless ctx && receiver_trusted?(ctx, defn.path, world, replaced_names, replaced_patterns, replaced_open, doubted)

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

    # Syntactic context around one `define_singleton_method` / `extend` call.
    Context = Data.define(
      :receiver, #: Prism::Node?
      :scope, #: Prism::Node
      :enclosing_blocks, #: Array[Symbol?] -- call names enclosing blocks (nil for lambda/proc)
      :in_conditional, #: bool
      :block_params, #: Set[Symbol]
      :local_writes, #: Hash[Symbol, Array[Prism::Node]]
      :tainted_locals #: Set[Symbol]
    )

    # Collect syntactic context for every literal `define_singleton_method` /
    # `extend` call in a file, keyed by start_offset.
    # @rbs text: String
    #: (String) -> Hash[Integer, Context]
    def self.call_contexts(text)
      contexts = {} #: Hash[Integer, Context]
      parsed = Trees.of(text)
      return contexts unless parsed.success?

      tainted = scope_tainted_locals(parsed.value)
      walk_context(parsed.value, parsed.value, [], false, Set.new, {}, tainted, contexts)
      contexts
    end
    private_class_method :call_contexts

    # Collect locals written via multi-assign, pattern/for/rescue targets,
    # operator-write, or inside loops/retries anywhere within `node`.
    # @rbs root: Prism::Node
    #: (Prism::Node) -> Set[Symbol]
    def self.scope_tainted_locals(root)
      tainted = Set.new #: Set[Symbol]
      stack = [[root, false]] #: Array[[Prism::Node, bool]]
      until stack.empty?
        pair = stack.pop or next
        node, in_loop = pair
        next_loop = in_loop || node.is_a?(Prism::WhileNode) || node.is_a?(Prism::UntilNode) ||
                    node.is_a?(Prism::ForNode) || node.is_a?(Prism::RetryNode) ||
                    (node.is_a?(Prism::CallNode) && !node.block.nil? && %i[loop times each map upto downto step].include?(node.name))
        case node
        when Prism::LocalVariableTargetNode
          tainted << node.name
        when Prism::LocalVariableWriteNode, Prism::LocalVariableOrWriteNode,
             Prism::LocalVariableAndWriteNode, Prism::LocalVariableOperatorWriteNode
          tainted << node.name if next_loop || node.is_a?(Prism::LocalVariableOperatorWriteNode)
        end
        node.compact_child_nodes.each { stack << [_1, next_loop] }
      end
      tainted
    end
    private_class_method :scope_tainted_locals

    # @rbs node: Prism::Node
    # @rbs scope: Prism::Node
    # @rbs blocks: Array[Symbol?]
    # @rbs cond: bool
    # @rbs block_params: Set[Symbol]
    # @rbs local_writes: Hash[Symbol, Array[Prism::Node]]
    # @rbs tainted: Set[Symbol]
    # @rbs out: Hash[Integer, Context]
    #: (Prism::Node, Prism::Node, Array[Symbol?], bool, Set[Symbol], Hash[Symbol, Array[Prism::Node]], Set[Symbol], Hash[Integer, Context]) -> void
    def self.walk_context(node, scope, blocks, cond, block_params, local_writes, tainted, out)
      if node.is_a?(Prism::DefNode) || node.is_a?(Prism::ClassNode) || node.is_a?(Prism::ModuleNode)
        scope = node
        local_writes = {} #: Hash[Symbol, Array[Prism::Node]]
        block_params = Set.new
        blocks = [] #: Array[Symbol?]
        cond = false
        tainted = scope_tainted_locals(node)
      end

      if node.is_a?(Prism::LocalVariableWriteNode) || node.is_a?(Prism::LocalVariableOrWriteNode) || node.is_a?(Prism::LocalVariableAndWriteNode)
        (local_writes[node.name] ||= []) << node.value
      elsif node.is_a?(Prism::ForNode)
        next_params = block_params.dup
        next_params << node.index.name if node.index.is_a?(Prism::LocalVariableTargetNode)
        walk_context(node.collection, scope, blocks, true, block_params, local_writes, tainted, out)
        walk_context(node.statements, scope, blocks, true, next_params, local_writes, tainted, out) if node.statements
        return
      elsif node.is_a?(Prism::CallNode) && %i[define_singleton_method extend].include?(node.name)
        out[node.location.start_offset] = Context.new(
          receiver: node.receiver,
          scope:,
          enclosing_blocks: blocks.dup,
          in_conditional: cond,
          block_params: block_params.dup,
          local_writes: local_writes.transform_values(&:dup),
          tainted_locals: tainted
        )
      end

      next_cond = cond || node.is_a?(Prism::IfNode) || node.is_a?(Prism::UnlessNode) ||
                  node.is_a?(Prism::CaseNode) || node.is_a?(Prism::CaseMatchNode) ||
                  node.is_a?(Prism::AndNode) || node.is_a?(Prism::OrNode)

      if node.is_a?(Prism::CallNode) && node.block.is_a?(Prism::BlockNode)
        walk_context(node.receiver, scope, blocks, next_cond, block_params, local_writes, tainted, out) if node.receiver
        walk_context(node.arguments, scope, blocks, next_cond, block_params, local_writes, tainted, out) if node.arguments
        blk = node.block #: Prism::BlockNode
        next_params = block_params | extract_block_params(blk)
        walk_context(blk, scope, [*blocks, node.name], next_cond, next_params, local_writes, tainted, out)
        return
      elsif node.is_a?(Prism::LambdaNode)
        walk_context(node.body, scope, [*blocks, nil], next_cond, block_params, local_writes, tainted, out) if node.body
        return
      end

      node.compact_child_nodes.each do |child|
        walk_context(child, scope, blocks, next_cond, block_params, local_writes, tainted, out)
      end
    end
    private_class_method :walk_context

    # @rbs block: Prism::BlockNode
    #: (Prism::BlockNode) -> Set[Symbol]
    def self.extract_block_params(block)
      params = block.parameters
      names = Set.new #: Set[Symbol]
      case params
      when Prism::NumberedParametersNode
        (1..9).each { names << :"_#{_1}" }
      when Prism::ItParametersNode
        names << :it
      when Prism::BlockParametersNode
        inner = params.parameters or return names
        collect_param_names = lambda do |node|
          case node
          when Prism::RequiredParameterNode, Prism::OptionalParameterNode,
               Prism::RestParameterNode, Prism::RequiredKeywordParameterNode,
               Prism::OptionalKeywordParameterNode, Prism::KeywordRestParameterNode,
               Prism::LocalVariableTargetNode
            names << node.name if node.name
          when Prism::MultiTargetNode
            (node.lefts + node.rights).each { collect_param_names.call(_1) }
            collect_param_names.call(node.rest) if node.rest
          end
        end #: ^(untyped) -> void
        inner.requireds.each { collect_param_names.call(_1) }
        inner.optionals.each { collect_param_names.call(_1) }
        collect_param_names.call(inner.rest) if inner.rest
        inner.posts.each { collect_param_names.call(_1) }
        inner.keywords.each { collect_param_names.call(_1) }
        collect_param_names.call(inner.keyword_rest) if inner.keyword_rest
      end
      names
    end
    private_class_method :extract_block_params

    # Reject narrowing when the receiver expression depends on an untrusted
    # block `self`, a replaced method (such as `Store.new`), `local_variable_set`
    # / `binding`, an overridden `is_a?` / `===` predicate, a tainted local, or
    # a block parameter / collection element when collections are mutated.
    # @rbs ctx: Context
    # @rbs path: String
    # @rbs world: World?
    # @rbs replaced_names: Set[String]
    # @rbs replaced_patterns: Array[Regexp]
    # @rbs replaced_open: bool
    # @rbs doubted: Set[[String, Integer]]
    #: (Context, String, World?, Set[String], Array[Regexp], bool, Set[[String, Integer]]) -> bool
    def self.receiver_trusted?(ctx, path, world, replaced_names, replaced_patterns, replaced_open, doubted)
      return true unless world

      # 1 & 2: Block whose `self` may be rebound via `instance_exec` or `define_method`.
      if ctx.enclosing_blocks.any? { |name| name.nil? || %i[proc lambda new].include?(name) || world.rebinds_block_self.include?(name) }
        return false
      end

      recv = ctx.receiver or return false
      return false if replaced_open

      # Walk the receiver expression, local variable RHSs in scope, and
      # direct app method bodies returned by calls in the receiver.
      seen_locals = Set.new #: Set[Symbol]
      seen_methods = Set.new #: Set[Symbol]
      stack = [recv] #: Array[Prism::Node]
      reads_local = false
      reads_collection = false

      until stack.empty?
        cur = stack.pop or next
        case cur
        when Prism::ItLocalVariableReadNode
          reads_local = true
          return false if world.array_mutated
        when Prism::LocalVariableReadNode
          reads_local = true
          return false if ctx.tainted_locals.include?(cur.name)
          return false if ctx.block_params.include?(cur.name) && world.array_mutated

          if seen_locals.add?(cur.name)
            (ctx.local_writes[cur.name] || []).each do |rhs|
              return false if doubted.include?([path, rhs.location.start_line])

              stack << rhs
            end
          end
        when Prism::ClassVariableReadNode, Prism::GlobalVariableReadNode
          return false
        when Prism::CallNode
          name_s = cur.name.to_s
          return false if replaced_names.include?(name_s) || replaced_patterns.any? { _1.match?(name_s) }
          return false if COLLECTION_READERS.include?(cur.name) && world.array_mutated

          if seen_methods.add?(cur.name)
            (world.defs_by_name[cur.name] || []).each do |defn|
              stack << defn.body if defn.body
            end
          end
        when Prism::BlockNode, Prism::LambdaNode
          reads_collection = true
        end
        stack.concat(cur.compact_child_nodes) unless cur.is_a?(Prism::DefNode)
      end

      return false if reads_collection && world.array_mutated
      # 4: `binding.local_variable_set` / `eval` can rewrite any local variable.
      return false if reads_local && world.binding_escapes
      # 5: Overridden `is_a?` / `kind_of?` / `instance_of?` / `===` / `class` / `nil?` / etc.
      return false if world.overridden_type_tests && (ctx.in_conditional || reads_local)

      true
    end
    private_class_method :receiver_trusted?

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
