# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require "set"
require_relative "../facts"
require_relative "../results"
require_relative "../trees"

module Sigfactory
  # Discovers guard-chain runner base classes from library source files and
  # narrows nilable class-ivar readers returned by guarded actions when every
  # non-halting path through the registered steps writes a non-nil value and
  # nothing clears it or bypasses the runner.
  #
  # Implements the condition formalized in CurrentGuard.lean:
  #   - Each step registered on the class either halts the runner or leaves
  #     the target reader non-nil (`guardsAttr`).
  #   - Subsequent steps and the action prefix before the read preserve that
  #     non-nil guarantee (`preservesAttr`).
  #   - No code calls the guarded action directly outside the runner.
  #
  # No library class or method name is hardcoded. Pure: texts, facts, and
  # result rows in; runner facts or narrowed result rows out.
  module GuardChains
    # A class-ivar reader/writer pair on a holder class (e.g. `Now.clerk` / `Now.clerk=`).
    Slot = Data.define(
      :owner, #: String
      :reader, #: String
      :writer, #: String
      :ivar #: String
    )

    # Calls that may redefine, invoke, or mutate methods/ivars/mixins dynamically.
    DYNAMIC = %i[
      send public_send __send__ try try! eval class_eval module_eval instance_eval
      instance_exec class_exec module_exec define_method define_singleton_method
      alias_method remove_method undef_method instance_variable_set
      instance_variable_get remove_instance_variable const_set const_get
      redefine_method redefine_singleton_method include prepend extend
      method public_method singleton_method binding using refine fork
    ].to_set.freeze #: Set[Symbol]

    # Constants whose `.new` / `.start` spawns concurrent execution sharing class state.
    CONCURRENT = %w[Thread Fiber Ractor].to_set.freeze #: Set[String]

    # Calls that unconditionally exit a guard step without continuing the runner
    # (when not overridden anywhere in the scanned texts).
    RAISERS = %i[raise fail].to_set.freeze #: Set[Symbol]

    # Discover guard-chain runner base classes from library source texts.
    # A runner class defines:
    #   - a singleton list reader `def self.<list> = @<list_ivar> ||= []`
    #   - a singleton registration method `def self.<register>(step) = <list> << step`
    #   - an instance halt method `def <halt> = @<flag> = true`
    #   - an instance run method `def <run>(action)` that iterates
    #     `self.class.<list>.each { |step| send(step); return if @<flag> }`
    #     and then calls `send(action)`.
    # Duplicate definitions of the same class across library files disqualify it.
    # @rbs texts: Hash[String, String]
    #: (Hash[String, String]) -> Array[Facts::LibraryGuard]
    def self.runners(texts)
      by_owner = Hash.new { |h, k| h[k] = [] } #: Hash[String, Array[[Prism::ClassNode, Array[String]]]]
      texts.each_value do |source|
        parsed = Trees.of(source)
        next unless parsed.success?

        walk_classes(parsed.value, []) do |node, full_name, scope|
          by_owner[full_name] << [node, scope]
        end
      end

      found = [] #: Array[Facts::LibraryGuard]
      by_owner.each do |full_name, entries|
        next unless entries.size == 1

        node, scope = entries.first
        runner = extract_runner(node, full_name, scope)
        found << runner if runner
      end
      found
    end

    # Narrow `results` for action methods guarded by `runners`. Returns the
    # same array object when nothing changes.
    # @rbs results: Array[Results::Result]
    # @rbs texts: Hash[String, String] -- all checked and unchecked source texts
    # @rbs runners: Array[Facts::LibraryGuard]
    # @rbs library_runs: Array[Facts::LibraryRun]?
    #: (Array[Results::Result], Hash[String, String], Array[Facts::LibraryGuard], ?library_runs: Array[Facts::LibraryRun]?) -> Array[Results::Result]
    def self.narrow(results, texts, runners, library_runs: nil)
      narrow_with_notes(results, texts, runners, library_runs:).first
    end

    # Narrow `results` for action methods guarded by `runners` and return
    # `[next_results, notes]` where `notes` maps `path => { line => type }` for
    # inline `#: <type>` narrowing in the checker.
    # @rbs results: Array[Results::Result]
    # @rbs texts: Hash[String, String]
    # @rbs runners: Array[Facts::LibraryGuard]
    # @rbs library_runs: Array[Facts::LibraryRun]?
    #: (Array[Results::Result], Hash[String, String], Array[Facts::LibraryGuard], ?library_runs: Array[Facts::LibraryRun]?) -> [Array[Results::Result], Hash[String, Hash[Integer, String]]]
    def self.narrow_with_notes(results, texts, runners, library_runs: nil)
      empty_notes = {} #: Hash[String, Hash[Integer, String]]
      return [results, empty_notes] if results.empty? || texts.empty? || runners.empty?

      trees = {} #: Hash[String, Prism::Node]
      texts.each do |path, source|
        parsed = Trees.of(source)
        return [results, empty_notes] unless parsed.success?

        trees[path] = parsed.value
      end

      return [results, empty_notes] if unsafe_world?(trees)

      all_classes = collect_all_classes(trees)
      # Reject ambiguous short constant names so lexical nesting can never be misresolved.
      return [results, empty_notes] if ambiguous_short_names?(all_classes)

      slots = discover_slots(all_classes)
      return [results, empty_notes] if slots.empty?

      guarded = guarded_actions(trees, all_classes, runners, slots, library_runs)
      return [results, empty_notes] if guarded.empty?

      notes = {} #: Hash[String, Hash[Integer, String]]
      changed = false
      next_results = results.map do |row|
        owner = row.owner&.delete_prefix("::")
        next row if row.singleton || !owner || !guarded.include?([owner, row.name])

        non_nil = strip_nil(row.body)
        next row unless non_nil

        if (source = texts[row.path])
          line_text = source.lines[row.line - 1].to_s
          (notes[row.path] ||= {})[row.line] = non_nil unless line_text.match?(/\s#/)
        end
        changed = true
        row.with(body: non_nil)
      end
      [changed ? next_results : results, notes]
    end

    # Compute `#: <type>` line notes for `sigfactory check` from already-written
    # signatures (without rerunning inference). Only annotates lines that
    # `GuardChains` itself proves guarded and whose signature is non-nil.
    # @rbs files: Hash[String, String]
    # @rbs runners: Array[Facts::LibraryGuard]
    # @rbs return_type_of: ^(String, String) -> String?
    # @rbs library_runs: Array[Facts::LibraryRun]?
    #: (Hash[String, String], Array[Facts::LibraryGuard], ^(String, String) -> String?, ?library_runs: Array[Facts::LibraryRun]?) -> Hash[String, Hash[Integer, String]]
    def self.runner_notes(files, runners, return_type_of, library_runs: nil)
      notes = {} #: Hash[String, Hash[Integer, String]]
      return notes if files.empty? || runners.empty?

      trees = {} #: Hash[String, Prism::Node]
      files.each do |path, source|
        parsed = Trees.of(source)
        return notes unless parsed.success?

        trees[path] = parsed.value
      end

      return notes if unsafe_world?(trees)

      all_classes = collect_all_classes(trees)
      return notes if ambiguous_short_names?(all_classes)

      slots = discover_slots(all_classes)
      return notes if slots.empty?

      guarded = guarded_actions(trees, all_classes, runners, slots, library_runs)
      return notes if guarded.empty?

      trees.each do |path, tree|
        walk_classes(tree, []) do |klass, full_name, _|
          next unless klass.body.is_a?(Prism::StatementsNode)

          klass.body.body.each do |stmt|
            next unless stmt.is_a?(Prism::DefNode) && stmt.receiver.nil?

            action_name = stmt.name.to_s
            next unless guarded.include?([full_name, action_name])

            type = return_type_of.call(full_name, action_name) or next
            next if %w[nil untyped top bot void].include?(type) || Results.arms(type).include?("nil")

            line = stmt.location.start_line
            line_text = files[path].to_s.lines[line - 1].to_s
            (notes[path] ||= {})[line] = type unless line_text.match?(/\s#/)
          end
        end
      end
      notes
    end

    # Rails `before_action` guard integration for `CurrentAttributes` readers.
    # For each controller action whose unconditional `before_action` chain
    # (following up to 2 hops of helper methods on self) satisfies
    # CurrentGuard.lean's `guardsAttr` for a nilable `Current.<attr>` reader,
    # return `[narrowed_actions, line_notes]`:
    #   - `narrowed_actions`: `{ [controller_name, action_name] => non_nil_type }`
    #     for actions whose body is solely `Current.<attr>` (and no reset/overwrite).
    #   - `line_notes`: `{ path => { line => non_nil_type } }` for `#: <type>`
    #     annotations so the checker accepts the narrowed return type.
    # @rbs files: Hash[String, String]
    # @rbs controllers: Array[Facts::Controller]
    # @rbs readers: Array[[String, String, String]] -- `[owner, reader_name, plain_type]`
    # @rbs replaced: Set[Symbol]?
    # @rbs model_names: Set[String]
    #: (Hash[String, String], Array[Facts::Controller], Array[[String, String, String]], ?replaced: Set[Symbol]?, ?model_names: Set[String]) -> [Hash[[String, String], String], Hash[String, Hash[Integer, String]]]
    def self.guarded_controller_actions(files, controllers, readers, replaced: nil, model_names: Set.new)
      narrowed = {} #: Hash[[String, String], String]
      notes = {} #: Hash[String, Hash[Integer, String]]
      return [narrowed, notes] if files.empty? || controllers.empty? || readers.empty?

      nilable_readers = readers.filter_map do |owner, reader_name, plain_type|
        non_nil = strip_nil(plain_type)
        next unless non_nil

        [owner.delete_prefix("::"), reader_name, non_nil] #: [String, String, String]
      end
      return [narrowed, notes] if nilable_readers.empty?

      trees = {} #: Hash[String, Prism::Node]
      files.each do |path, source|
        parsed = Trees.of(source)
        return [narrowed, notes] unless parsed.success?

        trees[path] = parsed.value
      end

      all_classes = collect_all_classes(trees)
      ctrl_names = controllers.to_set { _1.name.delete_prefix("::") }
      return [narrowed, notes] if ctrl_names.any? { ambiguous_short_name?(all_classes, _1) }
      return [narrowed, notes] if dynamic_eval_present?(trees, ctrl_names, nilable_readers.to_set { _1[0] })

      app_defs = collect_app_def_names(trees)
      dynamic_defs = collect_dynamic_def_names(trees)
      halts = (%i[redirect_to head render raise fail] - (replaced ? replaced.to_a : [])).to_set
      halts_safe = halts.reject { app_defs.include?(_1) || dynamic_defs.include?(_1) }.to_set

      # Index all controller method DefNodes by [path, line].
      defs_by_place = {} #: Hash[[String, Integer], Prism::DefNode]
      trees.each do |path, tree|
        walk_nodes(tree) do |node|
          defs_by_place[[path, node.location.start_line]] = node if node.is_a?(Prism::DefNode)
        end
      end

      controllers.each do |controller|
        next unless controller.arounds.empty?

        ctrl_name = controller.name.delete_prefix("::")
        controller.actions.each do |action_name|
          action_place = controller.defined[action_name] or next
          action_def = defs_by_place[[action_place.path, action_place.line]] or next
          next unless no_params?(action_def)
          next if controller_action_called_directly?(trees, controller, controllers, all_classes, action_name)

          running = controller.callbacks.select { _1.runs?(action_name) }
          next if running.empty?

          body = action_def.body or next
          lines = files[action_place.path].to_s.lines
          nilable_readers.each do |owner, reader_name, non_nil|
            slot = Slot.new(owner:, reader: reader_name, writer: "#{reader_name}=", ivar: "@#{reader_name}")
            next if ambiguous_short_name?(all_classes, owner)
            next if slot_owner_aliased?(trees, owner)

            mutators = slot_mutators(trees, slot) | dynamic_defs
            next unless controller_callbacks_guard?(running, controller, defs_by_place, slot, all_classes, halts_safe, mutators, model_names)

            slot_call = sole_statement(body)
            if match_slot_read?(slot_call, owner, reader_name)
              narrowed[[ctrl_name, action_name]] = non_nil
              note_line = slot_call&.location&.end_line
              if note_line && note_line == action_def.location.start_line
                line_text = lines[note_line - 1].to_s
                (notes[action_place.path] ||= {})[note_line] = non_nil unless line_text.match?(/\s#/)
              end
              break
            end

            # Otherwise narrow single-line `@ivar = Owner.<reader>` / `local = Owner.<reader>`
            # statements before any statement that may mutate or reset the slot.
            stmts = body.is_a?(Prism::StatementsNode) ? body.body : [body]
            marked = false
            stmts.each do |stmt|
              if stmt.is_a?(Prism::InstanceVariableWriteNode) || stmt.is_a?(Prism::LocalVariableWriteNode)
                if match_slot_read?(stmt.value, owner, reader_name) && stmt.location.start_line == stmt.location.end_line
                  line_text = lines[stmt.location.start_line - 1].to_s
                  after = line_text.byteslice(stmt.location.end_column..).to_s.strip
                  if after.empty? && !line_text.match?(/\s#/)
                    (notes[action_place.path] ||= {})[stmt.location.start_line] = non_nil
                    marked = true
                  end
                  next
                end
                break unless pure_expr?(stmt.value, slot, "", mutators)
              else
                break unless pure_expr?(stmt, slot, "", mutators)
              end
            end
            break if marked
          end
        end
      end
      [narrowed, notes]
    end

    # Extract a `Facts::LibraryGuard` from a class node, or nil.
    # @rbs klass: Prism::ClassNode
    # @rbs full_name: String
    # @rbs scope: Array[String]
    #: (Prism::ClassNode, String, Array[String]) -> Facts::LibraryGuard?
    def self.extract_runner(klass, full_name, scope)
      if klass.superclass
        sup = const_name(klass.superclass)
        root_ok = sup && (%w[::Object ::BasicObject].include?(sup) || (scope.empty? && %w[Object BasicObject].include?(sup)))
        return nil unless root_ok
      end

      defs = collect_defs(klass.body)
      return nil unless defs

      singleton_defs, instance_defs = defs
      list_info = find_list_reader(singleton_defs) or return nil
      list_name, _list_ivar = list_info

      register_name = find_register(singleton_defs, list_name) or return nil
      halt_info = find_halt(instance_defs) or return nil
      halt_name, flag_ivar, halt_sym = halt_info

      run_info = find_run(instance_defs, list_name, flag_ivar, halt_sym) or return nil
      run_name, pred_name = run_info

      # Require exactly those 4 methods (plus the exact predicate method referenced by `until`).
      return nil unless singleton_defs.keys.sort == [list_name, register_name].sort
      expected_instances = pred_name ? [halt_name, run_name, pred_name].sort : [halt_name, run_name].sort
      return nil unless instance_defs.keys.sort == expected_instances

      Facts::LibraryGuard.new(
        owner: full_name,
        register: register_name,
        list: list_name,
        halt: halt_name,
        run: run_name,
        pred: pred_name
      )
    end
    private_class_method :extract_runner

    # Collect `[singleton_defs, instance_defs]` at the top level of a class body,
    # also flattening `class << self` blocks for singleton definitions and
    # skipping bare `private` / `protected` / `public` visibility calls.
    # @rbs body: Prism::Node?
    #: (Prism::Node?) -> [Hash[String, Prism::DefNode], Hash[String, Prism::DefNode]]?
    def self.collect_defs(body)
      return nil unless body.is_a?(Prism::StatementsNode)

      singletons = {} #: Hash[String, Prism::DefNode]
      instances = {} #: Hash[String, Prism::DefNode]
      body.body.each do |stmt|
        case stmt
        when Prism::DefNode
          if stmt.receiver.is_a?(Prism::SelfNode)
            name = stmt.name.to_s
            return nil if singletons.key?(name)

            singletons[name] = stmt
          elsif stmt.receiver.nil?
            name = stmt.name.to_s
            return nil if instances.key?(name)

            instances[name] = stmt
          else
            return nil
          end
        when Prism::SingletonClassNode
          return nil unless stmt.expression.is_a?(Prism::SelfNode)
          return nil unless stmt.body.is_a?(Prism::StatementsNode)

          stmt.body.body.each do |inner|
            return nil unless inner.is_a?(Prism::DefNode) && inner.receiver.nil?

            name = inner.name.to_s
            return nil if singletons.key?(name)

            singletons[name] = inner
          end
        when Prism::CallNode
          return nil unless stmt.receiver.nil? && stmt.arguments.nil? && stmt.block.nil? && %i[private protected public].include?(stmt.name)
        else
          return nil
        end
      end
      [singletons, instances]
    end
    private_class_method :collect_defs

    # Match `def self.<list> = @<ivar> ||= []` OR
    #   `def <list>; @<ivar> = [] unless @<ivar>; @<ivar>; end`.
    # @rbs singletons: Hash[String, Prism::DefNode]
    #: (Hash[String, Prism::DefNode]) -> [String, Symbol]?
    def self.find_list_reader(singletons)
      found = nil #: [String, Symbol]?
      singletons.each do |name, defn|
        next unless no_params?(defn)

        ivar = nil #: Symbol?
        if (stmt = sole_statement(defn.body))
          if stmt.is_a?(Prism::InstanceVariableOrWriteNode) && stmt.value.is_a?(Prism::ArrayNode) && stmt.value.elements.empty?
            ivar = stmt.name
          end
        elsif defn.body.is_a?(Prism::StatementsNode) && defn.body.body.size == 2
          first, second = defn.body.body
          if first.is_a?(Prism::UnlessNode) && first.else_clause.nil? &&
             first.predicate.is_a?(Prism::InstanceVariableReadNode) &&
             (assign = sole_statement(first.statements)) &&
             assign.is_a?(Prism::InstanceVariableWriteNode) && assign.name == first.predicate.name &&
             assign.value.is_a?(Prism::ArrayNode) && assign.value.elements.empty? &&
             second.is_a?(Prism::InstanceVariableReadNode) && second.name == first.predicate.name
            ivar = first.predicate.name
          end
        end
        next unless ivar

        return nil if found

        found = [name, ivar]
      end
      found
    end
    private_class_method :find_list_reader

    # Match `def self.<register>(step) = <list> << step` or `<list>.push(step)`.
    # @rbs singletons: Hash[String, Prism::DefNode]
    # @rbs list_name: String
    #: (Hash[String, Prism::DefNode], String) -> String?
    def self.find_register(singletons, list_name)
      found = nil #: String?
      singletons.each do |name, defn|
        param = single_required_param(defn) or next
        stmt = sole_statement(defn.body) or next
        next unless stmt.is_a?(Prism::CallNode) && %i[<< push].include?(stmt.name) && !stmt.block
        next unless receiver_is_list?(stmt.receiver, list_name)

        args = stmt.arguments&.arguments || []
        first = args.first
        next unless args.size == 1 && first.is_a?(Prism::LocalVariableReadNode) && first.name == param

        return nil if found

        found = name
      end
      found
    end
    private_class_method :find_register

    # Match `def <halt> = @<flag> = true` OR `def <halt> = @<flag> = :<sym>`
    # paired with a predicate `def <pred> = @<flag> == :<sym>`.
    # Returns `[halt_name, flag_ivar, halt_sym]` (`halt_sym` is nil for `true`).
    # @rbs instances: Hash[String, Prism::DefNode]
    #: (Hash[String, Prism::DefNode]) -> [String, Symbol, String?]?
    def self.find_halt(instances)
      found = nil #: [String, Symbol, String?]?
      instances.each do |name, defn|
        next unless no_params?(defn)

        stmt = sole_statement(defn.body) or next
        next unless stmt.is_a?(Prism::InstanceVariableWriteNode)
        halt_sym = case stmt.value
                   when Prism::TrueNode then nil
                   when Prism::SymbolNode then stmt.value.unescaped
                   else next
                   end

        return nil if found

        found = [name, stmt.name, halt_sym]
      end
      found
    end
    private_class_method :find_halt

    # Match:
    #   def <run>(action)
    #     self.class.<list>.each { |step| send(step); return if @<flag> }
    #     send(action)
    #   end
    # OR:
    #   def <run>(action)
    #     chain = [*self.class.<list>, action]
    #     public_send(chain.shift) until chain.empty? || <pred>
    #   end
    # Returns `[run_name, pred_name]` (`pred_name` is nil when reading `@<flag>` directly).
    # @rbs instances: Hash[String, Prism::DefNode]
    # @rbs list_name: String
    # @rbs flag_ivar: Symbol
    # @rbs halt_sym: String?
    #: (Hash[String, Prism::DefNode], String, Symbol, String?) -> [String, String?]?
    def self.find_run(instances, list_name, flag_ivar, halt_sym)
      found = nil #: [String, String?]?
      instances.each do |name, defn|
        param = single_required_param(defn) or next
        body = defn.body
        next unless body.is_a?(Prism::StatementsNode) && body.body.size == 2

        pred_name = nil #: String?
        ok = if halt_sym.nil? && each_guard_loop?(body.body[0], list_name, flag_ivar) && bare_dispatch_call?(body.body[1], param)
               true
             else
               matched, pred_name = until_guard_loop(body.body[0], body.body[1], param, list_name, flag_ivar, halt_sym, instances)
               matched
             end
        next unless ok

        return nil if found

        found = [name, pred_name]
      end
      found
    end
    private_class_method :find_run

    # @rbs first: Prism::Node
    # @rbs second: Prism::Node
    # @rbs param: Symbol
    # @rbs list_name: String
    # @rbs flag_ivar: Symbol
    # @rbs halt_sym: String?
    # @rbs instances: Hash[String, Prism::DefNode]
    #: (Prism::Node, Prism::Node, Symbol, String, Symbol, String?, Hash[String, Prism::DefNode]) -> [bool, String?]
    def self.until_guard_loop(first, second, param, list_name, flag_ivar, halt_sym, instances)
      return [false, nil] unless first.is_a?(Prism::LocalVariableWriteNode) && first.value.is_a?(Prism::ArrayNode)

      chain = first.name
      elems = first.value.elements
      return [false, nil] unless elems.size == 2
      return [false, nil] unless elems[0].is_a?(Prism::SplatNode) && self_class_list?(elems[0].expression, list_name)
      return [false, nil] unless elems[1].is_a?(Prism::LocalVariableReadNode) && elems[1].name == param
      return [false, nil] unless second.is_a?(Prism::UntilNode)

      pred = second.predicate
      return [false, nil] unless pred.is_a?(Prism::OrNode)
      return [false, nil] unless call_on_local?(pred.left, chain, :empty?)

      ok_pred, pred_name = halted_predicate(pred.right, flag_ivar, halt_sym, instances)
      return [false, nil] unless ok_pred

      call = sole_statement(second.statements)
      return [false, nil] unless call.is_a?(Prism::CallNode) && call.block.nil?
      return [false, nil] unless (call.receiver.nil? || call.receiver.is_a?(Prism::SelfNode)) && %i[send public_send __send__].include?(call.name)

      args = call.arguments&.arguments || []
      [args.size == 1 && call_on_local?(args.first, chain, :shift), pred_name]
    end
    private_class_method :until_guard_loop

    # @rbs node: Prism::Node?
    # @rbs list_name: String
    #: (Prism::Node?, String) -> bool
    def self.self_class_list?(node, list_name)
      return false unless node.is_a?(Prism::CallNode) && node.name.to_s == list_name && node.arguments.nil? && node.block.nil?

      cls_call = node.receiver
      cls_call.is_a?(Prism::CallNode) && cls_call.name == :class && cls_call.arguments.nil? && cls_call.block.nil? && cls_call.receiver.is_a?(Prism::SelfNode)
    end
    private_class_method :self_class_list?

    # @rbs node: Prism::Node?
    # @rbs local: Symbol
    # @rbs name: Symbol
    #: (Prism::Node?, Symbol, Symbol) -> bool
    def self.call_on_local?(node, local, name)
      node.is_a?(Prism::CallNode) && node.name == name && node.arguments.nil? && node.block.nil? &&
        node.receiver.is_a?(Prism::LocalVariableReadNode) && node.receiver.name == local
    end
    private_class_method :call_on_local?

    # @rbs node: Prism::Node
    # @rbs flag_ivar: Symbol
    # @rbs halt_sym: String?
    # @rbs instances: Hash[String, Prism::DefNode]
    #: (Prism::Node, Symbol, String?, Hash[String, Prism::DefNode]) -> [bool, String?]
    def self.halted_predicate(node, flag_ivar, halt_sym, instances)
      if node.is_a?(Prism::InstanceVariableReadNode)
        return [halt_sym.nil? && node.name == flag_ivar, nil]
      end
      return [false, nil] unless halt_sym && node.is_a?(Prism::CallNode) && (node.receiver.nil? || node.receiver.is_a?(Prism::SelfNode)) && node.arguments.nil? && node.block.nil?

      pred_name = node.name.to_s
      defn = instances[pred_name] or return [false, nil]
      stmt = sole_statement(defn.body) or return [false, nil]
      args = stmt.arguments&.arguments || [] if stmt.is_a?(Prism::CallNode)
      arg = args&.first
      ok = no_params?(defn) && stmt.is_a?(Prism::CallNode) && stmt.name == :== && stmt.block.nil? &&
           stmt.receiver.is_a?(Prism::InstanceVariableReadNode) && stmt.receiver.name == flag_ivar &&
           args&.size == 1 && arg.is_a?(Prism::SymbolNode) && arg.unescaped == halt_sym
      [ok, ok ? pred_name : nil]
    end
    private_class_method :halted_predicate

    # @rbs node: Prism::Node?
    # @rbs list_name: String
    # @rbs flag_ivar: Symbol
    #: (Prism::Node?, String, Symbol) -> bool
    def self.each_guard_loop?(node, list_name, flag_ivar)
      return false unless node.is_a?(Prism::CallNode) && node.name == :each && node.arguments.nil?

      recv = node.receiver
      return false unless recv.is_a?(Prism::CallNode) && recv.name.to_s == list_name && recv.arguments.nil? && recv.block.nil?

      cls_call = recv.receiver
      return false unless cls_call.is_a?(Prism::CallNode) && cls_call.name == :class && cls_call.arguments.nil? && cls_call.block.nil?
      return false unless cls_call.receiver.is_a?(Prism::SelfNode)

      block = node.block
      return false unless block.is_a?(Prism::BlockNode)

      step_param = block_single_param(block) or return false
      stmts = block.body
      return false unless stmts.is_a?(Prism::StatementsNode) && stmts.body.size == 2
      return false unless bare_dispatch_call?(stmts.body[0], step_param)

      ret = stmts.body[1]
      return false unless ret.is_a?(Prism::IfNode) && ret.subsequent.nil?

      pred = ret.predicate
      return false unless pred.is_a?(Prism::InstanceVariableReadNode) && pred.name == flag_ivar

      then_stmt = sole_statement(ret.statements)
      then_stmt.is_a?(Prism::ReturnNode) && then_stmt.arguments.nil?
    end
    private_class_method :each_guard_loop?

    # @rbs node: Prism::Node?
    # @rbs param: Symbol
    #: (Prism::Node?, Symbol) -> bool
    def self.bare_dispatch_call?(node, param)
      return false unless node.is_a?(Prism::CallNode) && node.block.nil?
      return false unless node.receiver.nil? || node.receiver.is_a?(Prism::SelfNode)
      return false unless %i[send public_send __send__].include?(node.name)

      args = node.arguments&.arguments || []
      first = args.first
      args.size == 1 && first.is_a?(Prism::LocalVariableReadNode) && first.name == param
    end
    private_class_method :bare_dispatch_call?

    # Check for global dynamic, concurrent, or metaprogramming constructs that
    # could break guard soundness.
    # @rbs trees: Hash[String, Prism::Node]
    #: (Hash[String, Prism::Node]) -> bool
    def self.unsafe_world?(trees)
      trees.each_value do |tree|
        found_unsafe = false
        walk_nodes(tree) do |node|
          case node
          when Prism::CallNode
            found_unsafe = true if DYNAMIC.include?(node.name)
            recv = const_name(node.receiver)&.delete_prefix("::")
            found_unsafe = true if recv && CONCURRENT.include?(recv) && %i[new start].include?(node.name)
            found_unsafe = true if recv && %w[Class Module Struct Data].include?(recv) && %i[new define].include?(node.name)
          when Prism::AliasMethodNode, Prism::SingletonClassNode,
               Prism::ConstantWriteNode, Prism::ConstantOrWriteNode, Prism::ConstantAndWriteNode,
               Prism::ConstantPathWriteNode, Prism::ConstantPathOrWriteNode, Prism::ConstantPathAndWriteNode,
               Prism::ConstantTargetNode, Prism::ConstantPathTargetNode,
               Prism::BlockArgumentNode, Prism::CaseMatchNode, Prism::InNode
            found_unsafe = true
          when Prism::DefNode
            found_unsafe = true unless node.receiver.nil? || node.receiver.is_a?(Prism::SelfNode)
          end
        end
        return true if found_unsafe
      end
      false
    end
    private_class_method :unsafe_world?

    # Collect all ClassNodes keyed by full qualified name.
    # @rbs trees: Hash[String, Prism::Node]
    #: (Hash[String, Prism::Node]) -> Hash[String, Array[Prism::ClassNode]]
    def self.collect_all_classes(trees)
      classes = Hash.new { |h, k| h[k] = [] } #: Hash[String, Array[Prism::ClassNode]]
      trees.each_value do |tree|
        walk_classes(tree, []) { |node, name, _| classes[name] << node }
      end
      classes
    end
    private_class_method :collect_all_classes

    # Whether two distinct classes share the same unqualified short name as `name`.
    # @rbs classes: Hash[String, Array[Prism::ClassNode]]
    # @rbs name: String
    #: (Hash[String, Array[Prism::ClassNode]], String) -> bool
    def self.ambiguous_short_name?(classes, name)
      short = name.delete_prefix("::").split("::").last
      classes.keys.count { _1.split("::").last == short } > 1
    end
    private_class_method :ambiguous_short_name?

    # Whether two distinct classes share the same unqualified short name.
    # @rbs classes: Hash[String, Array[Prism::ClassNode]]
    #: (Hash[String, Array[Prism::ClassNode]]) -> bool
    def self.ambiguous_short_names?(classes)
      shorts = Set.new #: Set[String]
      classes.each_key do |name|
        short = name.split("::").last.to_s
        return true unless shorts.add?(short)
      end
      false
    end
    private_class_method :ambiguous_short_names?

    # Discover classes that expose a simple class-ivar getter/setter pair
    # (`def self.<r> = @<iv>` and `def self.<r>=(v); @<iv> = v; end`) with no
    # other reads/writes of `@<iv>` in the class.
    # @rbs classes: Hash[String, Array[Prism::ClassNode]]
    #: (Hash[String, Array[Prism::ClassNode]]) -> Hash[[String, String], Slot]
    def self.discover_slots(classes)
      slots = {} #: Hash[[String, String], Slot]
      classes.each do |owner, nodes|
        next unless nodes.size == 1

        klass = nodes.first
        next unless klass.body.is_a?(Prism::StatementsNode)

        singletons = {} #: Hash[String, Prism::DefNode]
        other_class_writes = Set.new #: Set[Symbol]
        ok = true
        klass.body.body.each do |stmt|
          if stmt.is_a?(Prism::DefNode) && stmt.receiver.is_a?(Prism::SelfNode)
            name = stmt.name.to_s
            ok = false if singletons.key?(name)
            singletons[name] = stmt
          else
            ok = false
          end
        end
        next unless ok

        readers = {} #: Hash[Symbol, String]
        writers = {} #: Hash[Symbol, String]
        singletons.each do |name, defn|
          if !name.end_with?("=") && no_params?(defn)
            stmt = sole_statement(defn.body)
            if stmt.is_a?(Prism::InstanceVariableReadNode)
              readers[stmt.name] = name
              next
            end
          elsif name.end_with?("=") && (param = single_required_param(defn))
            stmt = sole_statement(defn.body)
            if stmt.is_a?(Prism::InstanceVariableWriteNode) && stmt.value.is_a?(Prism::LocalVariableReadNode) && stmt.value.name == param
              writers[stmt.name] = name
              next
            end
          end
          walk_nodes(defn) do |n|
            other_class_writes << n.name if n.is_a?(Prism::InstanceVariableWriteNode) || n.is_a?(Prism::InstanceVariableOrWriteNode) || n.is_a?(Prism::InstanceVariableAndWriteNode) || n.is_a?(Prism::InstanceVariableOperatorWriteNode)
          end
        end

        readers.each do |ivar, reader|
          writer = writers[ivar] or next
          next unless writer == "#{reader}="
          next if other_class_writes.include?(ivar)

          slots[[owner, reader]] = Slot.new(owner:, reader:, writer:, ivar: ivar.to_s)
        end
      end
      slots
    end
    private_class_method :discover_slots

    # Find `[owner, action]` pairs whose returned slot read is provably non-nil
    # on every non-halting execution through `runner`.
    # @rbs trees: Hash[String, Prism::Node]
    # @rbs classes: Hash[String, Array[Prism::ClassNode]]
    # @rbs runners: Array[Facts::LibraryGuard]
    # @rbs slots: Hash[[String, String], Slot]
    # @rbs library_runs: Array[Facts::LibraryRun]?
    #: (Hash[String, Prism::Node], Hash[String, Array[Prism::ClassNode]], Array[Facts::LibraryGuard], Hash[[String, String], Slot], Array[Facts::LibraryRun]?) -> Set[[String, String]]
    def self.guarded_actions(trees, classes, runners, slots, library_runs)
      runner_map = runners.to_h { [_1.owner.delete_prefix("::"), _1] }
      # Reject if any runner base class is reopened anywhere in the scanned texts.
      return Set.new if runner_map.keys.any? { classes.key?(_1) }

      subclasses = Set.new #: Set[String]
      classes.each_value do |nodes|
        nodes.each do |node|
          sup = const_name(node.superclass)&.delete_prefix("::")
          subclasses << sup if sup
        end
      end

      app_defs = collect_app_def_names(trees)
      # Reject raisers if raise/fail is redefined anywhere in the scanned texts.
      raisers_safe = RAISERS.none? { app_defs.include?(_1) }

      guarded = Set.new #: Set[[String, String]]
      library_called = (library_runs || []).filter_map { _1.name if _1.place }.to_set

      classes.each do |owner, nodes|
        next unless nodes.size == 1
        next if subclasses.include?(owner)

        klass = nodes.first
        sup = const_name(klass.superclass)&.delete_prefix("::")
        runner = runner_map[sup] or next

        parsed = parse_guarded_class(klass, runner) or next
        steps, methods = parsed

        # Reject if the subclass overrides any runner method, or if anything
        # outside the class body calls register/list directly.
        forbidden = [runner.register, runner.list, runner.halt, runner.run]
        forbidden << runner.pred if runner.pred
        next if forbidden.any? { methods.key?(_1) }
        next if runner_state_touched?(trees, klass, runner)

        methods.each do |action_name, defn|
          next if steps.include?(action_name)
          next unless no_params?(defn)
          next if library_called.include?(action_name)

          slot_call = sole_statement(defn.body)
          slot = match_slot_read(slot_call, slots) or next

          # Require that nothing in the texts calls the action directly.
          next if called_directly?(trees, action_name)

          # Reject if any writer of `slot` lives outside the step bodies (by identity).
          step_nodes = steps.filter_map { methods[_1] }
          next unless slot_writers_inside_steps?(trees, slot, step_nodes)

          # Check the ordered step chain using CurrentGuard.lean's rules.
          next unless steps_guard_slot?(steps, methods, slot, runner, classes, app_defs, raisers_safe)

          guarded << [owner, action_name]
        end
      end
      guarded
    end
    private_class_method :guarded_actions

    # Collect every method name defined anywhere in `trees`.
    # @rbs trees: Hash[String, Prism::Node]
    #: (Hash[String, Prism::Node]) -> Set[Symbol]
    def self.collect_app_def_names(trees)
      names = Set.new #: Set[Symbol]
      trees.each_value do |tree|
        walk_nodes(tree) do |node|
          names << node.name if node.is_a?(Prism::DefNode)
        end
      end
      names
    end
    private_class_method :collect_app_def_names

    # Reject if anything in `trees` calls `runner.list` or calls `runner.register`
    # outside `klass`'s own direct body.
    # @rbs trees: Hash[String, Prism::Node]
    # @rbs klass: Prism::ClassNode
    # @rbs runner: Facts::LibraryGuard
    #: (Hash[String, Prism::Node], Prism::ClassNode, Facts::LibraryGuard) -> bool
    def self.runner_state_touched?(trees, klass, runner)
      allowed_regs = Set.new.compare_by_identity #: Set[Prism::Node]
      if klass.body.is_a?(Prism::StatementsNode)
        klass.body.body.each do |stmt|
          allowed_regs << stmt if stmt.is_a?(Prism::CallNode) && stmt.name.to_s == runner.register
        end
      end
      list_sym = runner.list.to_sym
      reg_sym = runner.register.to_sym
      trees.each_value do |tree|
        touched = false
        walk_nodes(tree) do |node|
          next unless node.is_a?(Prism::CallNode)

          touched = true if node.name == list_sym
          touched = true if node.name == reg_sym && !allowed_regs.include?(node)
        end
        return true if touched
      end
      false
    end
    private_class_method :runner_state_touched?

    # Parse top-level statements of a runner subclass: registration calls and
    # instance def nodes. Returns nil on any unexpected class-body statement.
    # @rbs klass: Prism::ClassNode
    # @rbs runner: Facts::LibraryGuard
    #: (Prism::ClassNode, Facts::LibraryGuard) -> [Array[String], Hash[String, Prism::DefNode]]?
    def self.parse_guarded_class(klass, runner)
      body = klass.body
      return nil unless body.is_a?(Prism::StatementsNode)

      steps = [] #: Array[String]
      methods = {} #: Hash[String, Prism::DefNode]
      body.body.each do |stmt|
        case stmt
        when Prism::DefNode
          return nil unless stmt.receiver.nil?

          name = stmt.name.to_s
          return nil if methods.key?(name)

          methods[name] = stmt
        when Prism::CallNode
          return nil unless stmt.receiver.nil? && stmt.name.to_s == runner.register && stmt.block.nil?

          args = stmt.arguments&.arguments || []
          first = args.first
          return nil unless args.size == 1 && first.is_a?(Prism::SymbolNode)

          steps << first.unescaped
        else
          return nil
        end
      end
      return nil if steps.empty?

      [steps, methods]
    end
    private_class_method :parse_guarded_class

    # Reject dynamic eval / const_set / redefine constructs that could change
    # methods or mutate Current outside static def bodies. A literal-block
    # `class_eval` / `module_eval` on an unrelated constant class is allowed
    # because its block body is still scanned by the checks below.
    # @rbs trees: Hash[String, Prism::Node]
    # @rbs ctrl_names: Set[String]
    # @rbs owner_names: Set[String]
    #: (Hash[String, Prism::Node], Set[String], Set[String]) -> bool
    def self.dynamic_eval_present?(trees, ctrl_names, owner_names)
      hard = %i[eval const_set redefine_method redefine_singleton_method].to_set
      block_evals = %i[class_eval module_eval instance_eval].to_set
      roots = %w[Object BasicObject Module Class Kernel].to_set
      trees.each_value do |tree|
        found = false
        walk_nodes(tree) do |cur|
          next unless cur.is_a?(Prism::CallNode)

          if hard.include?(cur.name)
            found = true
          elsif block_evals.include?(cur.name)
            recv = const_name(cur.receiver)&.delete_prefix("::")
            safe = cur.arguments.nil? && cur.block.is_a?(Prism::BlockNode) &&
                   !recv.nil? && !roots.include?(recv) &&
                   !ctrl_names.include?(recv) && !owner_names.include?(recv)
            found = true unless safe
          end
        end
        return true if found
      end
      false
    end
    private_class_method :dynamic_eval_present?

    # Method names created dynamically via `define_method`, `alias_method`,
    # `define_singleton_method`, or `delegate`, whose bodies are not DefNodes.
    # @rbs trees: Hash[String, Prism::Node]
    #: (Hash[String, Prism::Node]) -> Set[Symbol]
    def self.collect_dynamic_def_names(trees)
      names = Set.new #: Set[Symbol]
      trees.each_value do |tree|
        walk_nodes(tree) do |cur|
          case cur
          when Prism::AliasMethodNode
            names << cur.new_name.unescaped.to_sym if cur.new_name.is_a?(Prism::SymbolNode)
          when Prism::CallNode
            if %i[define_method define_singleton_method alias_method delegate].include?(cur.name)
              args = cur.arguments&.arguments || []
              args.each do |arg|
                names << arg.unescaped.to_sym if arg.is_a?(Prism::SymbolNode) || arg.is_a?(Prism::StringNode)
              end
            end
          end
        end
      end
      names
    end
    private_class_method :collect_dynamic_def_names

    # Whether any constant assignment aliases `owner` (e.g. `C = Current`).
    # @rbs trees: Hash[String, Prism::Node]
    # @rbs owner: String
    #: (Hash[String, Prism::Node], String) -> bool
    def self.slot_owner_aliased?(trees, owner)
      trees.each_value do |tree|
        found = false
        walk_nodes(tree) do |cur|
          val = case cur
                when Prism::ConstantWriteNode, Prism::ConstantOrWriteNode, Prism::ConstantAndWriteNode,
                     Prism::ConstantPathWriteNode, Prism::ConstantPathOrWriteNode, Prism::ConstantPathAndWriteNode
                  cur.value
                end
          found = true if val && const_name(val)&.delete_prefix("::") == owner
        end
        return true if found
      end
      false
    end
    private_class_method :slot_owner_aliased?

    # Method names that may directly or transitively mutate or reset `slot`
    # (calling `slot.writer`, calling anything on `slot.owner` other than `slot.reader`,
    # aliasing `slot.owner`, or calling a dynamic dispatch method).
    # @rbs trees: Hash[String, Prism::Node]
    # @rbs slot: Slot
    #: (Hash[String, Prism::Node], Slot) -> Set[Symbol]
    def self.slot_mutators(trees, slot)
      defs = Hash.new { |h, k| h[k] = [] } #: Hash[Symbol, Array[Prism::DefNode]]
      trees.each_value do |tree|
        walk_nodes(tree) { |n| defs[n.name] << n if n.is_a?(Prism::DefNode) }
      end

      writer_sym = slot.writer.to_sym
      mutators = Set.new #: Set[Symbol]
      calls_of = {} #: Hash[Symbol, Set[Symbol]]
      defs.each do |name, nodes|
        called = Set.new #: Set[Symbol]
        direct = false
        nodes.each do |defn|
          owner_reads = Set.new.compare_by_identity #: Set[Prism::Node]
          [defn.parameters, defn.body].compact.each do |part|
            walk_nodes(part) do |cur|
              case cur
              when Prism::CallNode
                called << cur.name
                if cur.name == writer_sym || DYNAMIC.include?(cur.name)
                  direct = true
                elsif const_name(cur.receiver)&.delete_prefix("::") == slot.owner
                  if cur.name.to_s == slot.reader && cur.arguments.nil? && cur.block.nil?
                    owner_reads << cur.receiver if cur.receiver
                  else
                    direct = true
                  end
                end
              when Prism::ConstantReadNode, Prism::ConstantPathNode
                direct = true if const_name(cur)&.delete_prefix("::") == slot.owner && !owner_reads.include?(cur)
              when Prism::BlockArgumentNode
                expr = cur.expression
                direct = true if expr.is_a?(Prism::SymbolNode) && (expr.unescaped == slot.writer || expr.unescaped == "reset" || DYNAMIC.include?(expr.unescaped.to_sym))
              end
            end
          end
        end
        calls_of[name] = called
        mutators << name if direct
      end

      loop do
        added = false
        calls_of.each do |name, called|
          next if mutators.include?(name)
          next unless called.any? { mutators.include?(_1) }

          mutators << name
          added = true
        end
        break unless added
      end
      mutators
    end
    private_class_method :slot_mutators

    # Match `Owner.<reader>` with no arguments and no block.
    # @rbs node: Prism::Node?
    # @rbs owner: String
    # @rbs reader_name: String
    #: (Prism::Node?, String, String) -> bool
    def self.match_slot_read?(node, owner, reader_name)
      node.is_a?(Prism::CallNode) && node.name.to_s == reader_name &&
        node.arguments.nil? && node.block.nil? &&
        const_name(node.receiver)&.delete_prefix("::") == owner
    end
    private_class_method :match_slot_read?

    # Whether a controller action may be called directly outside Rails dispatch.
    # Unlike `called_directly?` (which is global), a bare/self call in an unrelated
    # controller class does not disqualify this controller's action with the same name.
    # @rbs trees: Hash[String, Prism::Node]
    # @rbs controller: Facts::Controller
    # @rbs controllers: Array[Facts::Controller]
    # @rbs all_classes: Hash[String, Array[Prism::ClassNode]]
    # @rbs action_name: String
    #: (Hash[String, Prism::Node], Facts::Controller, Array[Facts::Controller], Hash[String, Array[Prism::ClassNode]], String) -> bool
    def self.controller_action_called_directly?(trees, controller, controllers, all_classes, action_name)
      target = action_name.to_sym
      ctrl_name = controller.name.delete_prefix("::")
      controller_names = controllers.to_set { _1.name.delete_prefix("::") }
      family = controller_family(ctrl_name, all_classes)

      trees.each_value do |tree|
        return true if direct_action_call_in?(tree, [], controller_names, family, target, action_name)
      end
      false
    end
    private_class_method :controller_action_called_directly?

    # Ancestors and descendants of `ctrl_name` across `all_classes`.
    # @rbs ctrl_name: String
    # @rbs all_classes: Hash[String, Array[Prism::ClassNode]]
    #: (String, Hash[String, Array[Prism::ClassNode]]) -> Set[String]
    def self.controller_family(ctrl_name, all_classes)
      parents = Hash.new { |h, k| h[k] = [] } #: Hash[String, Array[String]]
      children = Hash.new { |h, k| h[k] = [] } #: Hash[String, Array[String]]
      all_classes.each do |name, nodes|
        nodes.each do |node|
          next unless node.superclass

          sup = const_name(node.superclass)&.delete_prefix("::") or next
          parents[name] << sup
          children[sup] << name
        end
      end
      descendants = Set[ctrl_name]
      queue = [ctrl_name]
      until queue.empty?
        cur = queue.shift.to_s
        children[cur].each do |c|
          next if descendants.include?(c) || !all_classes.key?(c)

          descendants << c
          queue << c
        end
      end
      ancestors = Set[ctrl_name]
      queue = [ctrl_name]
      until queue.empty?
        cur = queue.shift.to_s
        parents[cur].each do |p|
          next if ancestors.include?(p) || !all_classes.key?(p)

          ancestors << p
          queue << p
        end
      end
      ancestors | descendants
    end
    private_class_method :controller_family

    # Check `ctrl_name` and its direct family for bare calls or unknown receivers.
    # @rbs node: Prism::Node
    # @rbs scope: Array[String]
    # @rbs controller_names: Set[String]
    # @rbs family: Set[String]
    # @rbs target: Symbol
    # @rbs action_name: String
    #: (Prism::Node, Array[String], Set[String], Set[String], Symbol, String) -> bool
    def self.direct_action_call_in?(node, scope, controller_names, family, target, action_name)
      if node.is_a?(Prism::ClassNode) || node.is_a?(Prism::ModuleNode)
        raw = const_name(node.constant_path)
        next_scope = if raw&.start_with?("::")
                       raw.delete_prefix("::").split("::")
                     elsif raw
                       scope + raw.split("::")
                     else
                       scope
                     end
        return node.child_nodes.compact.any? { direct_action_call_in?(_1, next_scope, controller_names, family, target, action_name) }
      end

      current_class = scope.join("::")
      if node.is_a?(Prism::BlockArgumentNode)
        expr = node.expression
        return true if expr.is_a?(Prism::SymbolNode) && expr.unescaped == action_name
      elsif node.is_a?(Prism::AliasMethodNode)
        return true if node.old_name.is_a?(Prism::SymbolNode) && node.old_name.unescaped == action_name
        return true if node.new_name.is_a?(Prism::SymbolNode) && node.new_name.unescaped == action_name
      elsif node.is_a?(Prism::SuperNode) || node.is_a?(Prism::ForwardingSuperNode)
        return true if family.include?(current_class)
      elsif node.is_a?(Prism::CallNode)
        if node.name == :alias_method
          args = node.arguments&.arguments || []
          return true if args.any? { (_1.is_a?(Prism::SymbolNode) || _1.is_a?(Prism::StringNode)) && _1.unescaped == action_name }
        end
        if %i[send public_send __send__ method public_method instance_method try try! instance_exec instance_eval eval].include?(node.name)
          first = node.arguments&.arguments&.first
          if first.is_a?(Prism::SymbolNode) || first.is_a?(Prism::StringNode)
            return true if first.unescaped == action_name
          else
            return true
          end
        end

        if node.name == target
          if node.receiver.nil? || node.receiver.is_a?(Prism::SelfNode)
            # Inside an unrelated controller class, bare `show` calls that controller's own action.
            unrelated_ctrl = controller_names.include?(current_class) && !family.include?(current_class)
            return true unless unrelated_ctrl
          else
            recv = node.receiver
            other = recv.is_a?(Prism::CallNode) && recv.name == :new && const_name(recv.receiver)&.delete_prefix("::")
            unrelated_new = other && controller_names.include?(other) && !family.include?(other)
            return true unless unrelated_new
          end
        end
      end

      node.child_nodes.compact.any? { direct_action_call_in?(_1, scope, controller_names, family, target, action_name) }
    end
    private_class_method :direct_action_call_in?

    # Whether `action_name` is called directly anywhere (outside `runner.run(:action)`).
    # @rbs trees: Hash[String, Prism::Node]
    # @rbs action_name: String
    #: (Hash[String, Prism::Node], String) -> bool
    def self.called_directly?(trees, action_name)
      target = action_name.to_sym
      trees.each_value do |tree|
        hit = false
        walk_nodes(tree) do |node|
          hit = true if node.is_a?(Prism::CallNode) && node.name == target
        end
        return true if hit
      end
      false
    end
    private_class_method :called_directly?

    # Check by AST node identity that no writer call for `slot` exists outside
    # the registered step bodies.
    # @rbs trees: Hash[String, Prism::Node]
    # @rbs slot: Slot
    # @rbs step_nodes: Array[Prism::DefNode]
    #: (Hash[String, Prism::Node], Slot, Array[Prism::DefNode]) -> bool
    def self.slot_writers_inside_steps?(trees, slot, step_nodes)
      inside = Set.new.compare_by_identity #: Set[Prism::Node]
      step_nodes.each do |step|
        walk_nodes(step) { |n| inside << n }
      end

      writer_sym = slot.writer.to_sym
      trees.each_value do |tree|
        bad = false
        walk_nodes(tree) do |node|
          bad = true if node.is_a?(Prism::CallNode) && node.name == writer_sym && !inside.include?(node)
        end
        return false if bad
      end
      true
    end
    private_class_method :slot_writers_inside_steps?

    # Thread `known` through a controller's ordered `before_action` callbacks,
    # allowing up to 2 hops into controller helper methods defined in `controller.defined`.
    # @rbs callbacks: Array[Facts::ActionCallback]
    # @rbs controller: Facts::Controller
    # @rbs defs_by_place: Hash[[String, Integer], Prism::DefNode]
    # @rbs slot: Slot
    # @rbs classes: Hash[String, Array[Prism::ClassNode]]
    # @rbs halts_safe: Set[Symbol]
    # @rbs app_defs: Set[Symbol]
    # @rbs model_names: Set[String]
    #: (Array[Facts::ActionCallback], Facts::Controller, Hash[[String, Integer], Prism::DefNode], Slot, Hash[String, Array[Prism::ClassNode]], Set[Symbol], Set[Symbol], Set[String]) -> bool
    def self.controller_callbacks_guard?(callbacks, controller, defs_by_place, slot, classes, halts_safe, app_defs, model_names)
      known = false #: bool | Symbol
      callbacks.each do |cb|
        name = cb.method
        if cb.conditional || name.nil? || !controller.defined.key?(name)
          known = false
          next
        end

        place = controller.defined.fetch(name)
        defn = defs_by_place[[place.path, place.line]]
        unless defn && no_params?(defn) && defn.body
          known = false
          next
        end

        state = check_controller_node(defn.body, known == true, controller, defs_by_place, slot, classes, halts_safe, app_defs, model_names, 2)
        if state == :fail
          known = false
          next
        end
        return true if state == :halted

        known = state
      end
      known == true
    end
    private_class_method :controller_callbacks_guard?

    # Abstract execution for Rails controller `before_action` callbacks using
    # CurrentGuard.lean's rules, with bounded 2-hop helper inlining on self.
    # @rbs node: Prism::Node
    # @rbs known: bool
    # @rbs controller: Facts::Controller
    # @rbs defs_by_place: Hash[[String, Integer], Prism::DefNode]
    # @rbs slot: Slot
    # @rbs classes: Hash[String, Array[Prism::ClassNode]]
    # @rbs halts_safe: Set[Symbol]
    # @rbs app_defs: Set[Symbol]
    # @rbs model_names: Set[String]
    # @rbs hops: Integer
    #: (Prism::Node, bool, Facts::Controller, Hash[[String, Integer], Prism::DefNode], Slot, Hash[String, Array[Prism::ClassNode]], Set[Symbol], Set[Symbol], Set[String], Integer) -> (bool | Symbol)
    def self.check_controller_node(node, known, controller, defs_by_place, slot, classes, halts_safe, app_defs, model_names, hops)
      case node
      when Prism::StatementsNode
        state = known #: bool | Symbol
        node.body.each_with_index do |stmt, index|
          state = check_controller_node(stmt, state == true, controller, defs_by_place, slot, classes, halts_safe, app_defs, model_names, hops)
          return :fail if state == :fail
          if state == :halted
            return index == node.body.size - 1 ? :halted : :fail
          end
        end
        state
      when Prism::IfNode
        return :fail unless pure_expr?(node.predicate, slot, "", app_defs)

        yes = node.statements ? check_controller_node(node.statements, known, controller, defs_by_place, slot, classes, halts_safe, app_defs, model_names, hops) : known
        no = node.subsequent ? check_controller_node(node.subsequent, known, controller, defs_by_place, slot, classes, halts_safe, app_defs, model_names, hops) : known
        combine_branches(yes, no)
      when Prism::UnlessNode
        return :fail unless pure_expr?(node.predicate, slot, "", app_defs)

        yes = node.statements ? check_controller_node(node.statements, known, controller, defs_by_place, slot, classes, halts_safe, app_defs, model_names, hops) : known
        no = node.else_clause ? check_controller_node(node.else_clause, known, controller, defs_by_place, slot, classes, halts_safe, app_defs, model_names, hops) : known
        combine_branches(yes, no)
      when Prism::ElseNode
        node.statements ? check_controller_node(node.statements, known, controller, defs_by_place, slot, classes, halts_safe, app_defs, model_names, hops) : known
      when Prism::ReturnNode
        :fail
      when Prism::CallNode
        if (node.receiver.nil? || node.receiver.is_a?(Prism::SelfNode)) && halts_safe.include?(node.name) && !node.block
          args = node.arguments&.arguments || []
          return args.all? { pure_expr?(_1, slot, "", app_defs) } ? :halted : :fail
        end

        if match_slot_write?(node, slot)
          args = node.arguments&.arguments || []
          return :fail unless args.size == 1 && pure_expr?(args.first, slot, "", app_defs)

          return guaranteed_non_nil?(args.first, classes, model_names:)
        end

        # Reject any other call on the slot owner (e.g. Current.reset / set / with).
        return :fail if const_name(node.receiver)&.delete_prefix("::") == slot.owner && node.name.to_s != slot.reader

        # Follow up to `hops` levels into no-arg helper methods on self.
        if hops.positive? && (node.receiver.nil? || node.receiver.is_a?(Prism::SelfNode)) && node.arguments.nil? && !node.block
          place = controller.defined[node.name.to_s]
          helper = place && defs_by_place[[place.path, place.line]]
          if helper && no_params?(helper) && helper.body
            return check_controller_node(helper.body, known, controller, defs_by_place, slot, classes, halts_safe, app_defs, model_names, hops - 1)
          end
        end

        return :fail if node.block || app_defs.include?(node.name)
        return :fail unless pure_expr?(node, slot, "", app_defs)

        known
      when Prism::InstanceVariableWriteNode, Prism::LocalVariableWriteNode
        return :fail unless pure_expr?(node.value, slot, "", app_defs)

        known
      when Prism::InstanceVariableReadNode, Prism::LocalVariableReadNode,
           Prism::StringNode, Prism::IntegerNode, Prism::FloatNode,
           Prism::SymbolNode, Prism::TrueNode, Prism::FalseNode, Prism::NilNode
        known
      else
        :fail
      end
    end
    private_class_method :check_controller_node

    # Thread `known` through the ordered `steps` using CurrentGuard.lean's rules.
    # @rbs steps: Array[String]
    # @rbs methods: Hash[String, Prism::DefNode]
    # @rbs slot: Slot
    # @rbs runner: Facts::LibraryGuard
    # @rbs classes: Hash[String, Array[Prism::ClassNode]]
    # @rbs app_defs: Set[Symbol]
    # @rbs raisers_safe: bool
    #: (Array[String], Hash[String, Prism::DefNode], Slot, Facts::LibraryGuard, Hash[String, Array[Prism::ClassNode]], Set[Symbol], bool) -> bool
    def self.steps_guard_slot?(steps, methods, slot, runner, classes, app_defs, raisers_safe)
      known = false #: bool | Symbol
      steps.each do |step_name|
        defn = methods[step_name] or return false
        return false unless no_params?(defn)
        return false unless defn.body

        state = check_node(defn.body, known == true, slot, runner.halt, classes, app_defs, raisers_safe)
        return false if state == :fail
        return true if state == :halted

        known = state
      end
      known == true
    end
    private_class_method :steps_guard_slot?

    # Abstract execution matching CurrentGuard.lean `check`:
    # returns `true` (guaranteed non-nil), `false` (unknown/may be nil),
    # `:halted` (every path halts the runner), or `:fail` (unproven control flow).
    # @rbs node: Prism::Node
    # @rbs known: bool
    # @rbs slot: Slot
    # @rbs halt_name: String
    # @rbs classes: Hash[String, Array[Prism::ClassNode]]
    # @rbs app_defs: Set[Symbol]
    # @rbs raisers_safe: bool
    #: (Prism::Node, bool, Slot, String, Hash[String, Array[Prism::ClassNode]], Set[Symbol], bool) -> (bool | Symbol)
    def self.check_node(node, known, slot, halt_name, classes, app_defs, raisers_safe)
      case node
      when Prism::StatementsNode
        state = known #: bool | Symbol
        node.body.each_with_index do |stmt, index|
          state = check_node(stmt, state == true, slot, halt_name, classes, app_defs, raisers_safe)
          return :fail if state == :fail
          if state == :halted
            # Only treat halt as terminal if nothing follows it in this sequence
            # (since setting @stopped = true does not itself return from the step).
            return index == node.body.size - 1 ? :halted : :fail
          end
        end
        state
      when Prism::IfNode
        return :fail unless pure_expr?(node.predicate, slot, halt_name, app_defs)

        yes = node.statements ? check_node(node.statements, known, slot, halt_name, classes, app_defs, raisers_safe) : known
        no = node.subsequent ? check_node(node.subsequent, known, slot, halt_name, classes, app_defs, raisers_safe) : known
        combine_branches(yes, no)
      when Prism::UnlessNode
        return :fail unless pure_expr?(node.predicate, slot, halt_name, app_defs)

        yes = node.statements ? check_node(node.statements, known, slot, halt_name, classes, app_defs, raisers_safe) : known
        no = node.else_clause ? check_node(node.else_clause, known, slot, halt_name, classes, app_defs, raisers_safe) : known
        combine_branches(yes, no)
      when Prism::ElseNode
        node.statements ? check_node(node.statements, known, slot, halt_name, classes, app_defs, raisers_safe) : known
      when Prism::CaseNode
        return :fail unless node.predicate.nil? || pure_expr?(node.predicate, slot, halt_name, app_defs)

        arms = node.conditions.map do |cond|
          return :fail unless cond.is_a?(Prism::WhenNode)
          return :fail unless cond.conditions.all? { pure_expr?(_1, slot, halt_name, app_defs) }

          cond.statements ? check_node(cond.statements, known, slot, halt_name, classes, app_defs, raisers_safe) : known
        end
        arms << (node.else_clause ? check_node(node.else_clause, known, slot, halt_name, classes, app_defs, raisers_safe) : known)
        arms.reduce { |a, b| combine_branches(a, b) } || known
      when Prism::ParenthesesNode
        node.body ? check_node(node.body, known, slot, halt_name, classes, app_defs, raisers_safe) : known
      when Prism::BeginNode
        return :fail if node.rescue_clause || node.ensure_clause

        node.statements ? check_node(node.statements, known, slot, halt_name, classes, app_defs, raisers_safe) : known
      when Prism::ReturnNode
        # Returning from a step exits only the step, never the runner.
        :fail
      when Prism::CallNode
        if node.receiver.nil? || node.receiver.is_a?(Prism::SelfNode)
          return :halted if node.name.to_s == halt_name && node.arguments.nil? && node.block.nil?
          return :halted if raisers_safe && RAISERS.include?(node.name) && (node.arguments&.arguments || []).all? { pure_expr?(_1, slot, halt_name, app_defs) }
        end

        if match_slot_write?(node, slot)
          args = node.arguments&.arguments || []
          return :fail unless args.size == 1 && pure_expr?(args.first, slot, halt_name, app_defs)

          return guaranteed_non_nil?(args.first, classes)
        end

        return :fail if node.block || app_defs.include?(node.name)
        return :fail unless pure_expr?(node, slot, halt_name, app_defs)

        known
      when Prism::LocalVariableWriteNode, Prism::InstanceVariableWriteNode
        return :fail unless pure_expr?(node.value, slot, halt_name, app_defs)

        known
      when Prism::InstanceVariableReadNode, Prism::LocalVariableReadNode,
           Prism::StringNode, Prism::IntegerNode, Prism::FloatNode,
           Prism::SymbolNode, Prism::TrueNode, Prism::FalseNode, Prism::NilNode
        known
      else
        :fail
      end
    end
    private_class_method :check_node

    # Whether an expression contains no slot writes, halt calls, blocks,
    # nested defs, or calls to app-defined methods (which might mutate the slot
    # or flag as a side effect).
    # @rbs node: Prism::Node?
    # @rbs slot: Slot
    # @rbs halt_name: String
    # @rbs app_defs: Set[Symbol]
    #: (Prism::Node?, Slot, String, Set[Symbol]) -> bool
    def self.pure_expr?(node, slot, halt_name, app_defs)
      return true if node.nil?

      ok = true
      writer_sym = slot.writer.to_sym
      halt_sym = halt_name.to_sym
      owner_reads = Set.new.compare_by_identity #: Set[Prism::Node]
      walk_nodes(node) do |cur|
        case cur
        when Prism::CallNode
          if cur.block || cur.name == writer_sym || cur.name == halt_sym || app_defs.include?(cur.name) || DYNAMIC.include?(cur.name)
            ok = false
          elsif const_name(cur.receiver)&.delete_prefix("::") == slot.owner
            if cur.name.to_s == slot.reader && cur.arguments.nil? && cur.block.nil?
              owner_reads << cur.receiver if cur.receiver
            else
              ok = false
            end
          end
        when Prism::ConstantReadNode, Prism::ConstantPathNode
          ok = false if const_name(cur)&.delete_prefix("::") == slot.owner && !owner_reads.include?(cur)
        when Prism::DefNode, Prism::LambdaNode, Prism::BlockNode
          ok = false
        end
      end
      ok
    end
    private_class_method :pure_expr?

    # @rbs a: bool | Symbol
    # @rbs b: bool | Symbol
    #: (bool | Symbol, bool | Symbol) -> (bool | Symbol)
    def self.combine_branches(a, b)
      return :fail if a == :fail || b == :fail
      return :halted if a == :halted && b == :halted
      return b if a == :halted
      return a if b == :halted

      a == true && b == true
    end
    private_class_method :combine_branches

    # @rbs node: Prism::Node?
    # @rbs classes: Hash[String, Array[Prism::ClassNode]]
    # @rbs model_names: Set[String]
    #: (Prism::Node?, Hash[String, Array[Prism::ClassNode]], ?model_names: Set[String]) -> bool
    def self.guaranteed_non_nil?(node, classes, model_names: Set.new)
      case node
      when Prism::StringNode, Prism::IntegerNode, Prism::FloatNode, Prism::SymbolNode,
           Prism::TrueNode, Prism::FalseNode, Prism::ArrayNode, Prism::HashNode
        true
      when Prism::ParenthesesNode
        inner = sole_statement(node.body)
        guaranteed_non_nil?(inner, classes, model_names:)
      when Prism::CallNode
        return false unless node.name == :new && node.block.nil?

        klass_name = const_name(node.receiver)&.delete_prefix("::") or return false
        return false if ambiguous_short_name?(classes, klass_name)

        nodes = classes[klass_name]
        return false unless nodes.size == 1

        klass = nodes.first
        # Require no superclass (or Object/BasicObject, or a known Rails model
        # whose ancestors do not redefine `new`) so `self.new` cannot return nil.
        to_check = [klass] #: Array[Prism::ClassNode]
        if model_names.include?(klass_name)
          seen_anc = Set[klass_name]
          cur_node = klass
          while cur_node.superclass
            sup = const_name(cur_node.superclass)&.delete_prefix("::") or break
            break if seen_anc.include?(sup)

            seen_anc << sup
            anc_nodes = classes[sup]
            break unless anc_nodes.size == 1

            cur_node = anc_nodes.first
            to_check << cur_node
          end
        elsif klass.superclass
          sup = const_name(klass.superclass)&.delete_prefix("::")
          return false unless %w[Object BasicObject].include?(sup)
        end

        to_check.all? do |node_to_check|
          body = node_to_check.body
          next true if body.nil?
          next false unless body.is_a?(Prism::StatementsNode)

          body.body.none? do |stmt|
            (stmt.is_a?(Prism::DefNode) && stmt.receiver.is_a?(Prism::SelfNode) && stmt.name == :new) ||
              stmt.is_a?(Prism::SingletonClassNode) ||
              stmt.is_a?(Prism::AliasMethodNode) ||
              (stmt.is_a?(Prism::CallNode) && %i[extend define_singleton_method alias_method].include?(stmt.name))
          end
        end
      else
        false
      end
    end
    private_class_method :guaranteed_non_nil?

    # @rbs node: Prism::Node?
    # @rbs slots: Hash[[String, String], Slot]
    #: (Prism::Node?, Hash[[String, String], Slot]) -> Slot?
    def self.match_slot_read(node, slots)
      return nil unless node.is_a?(Prism::CallNode) && node.arguments.nil? && node.block.nil?

      owner = const_name(node.receiver)&.delete_prefix("::") or return nil
      slots[[owner, node.name.to_s]]
    end
    private_class_method :match_slot_read

    # @rbs node: Prism::CallNode
    # @rbs slot: Slot
    #: (Prism::CallNode, Slot) -> bool
    def self.match_slot_write?(node, slot)
      return false unless node.name.to_s == slot.writer && node.block.nil?

      const_name(node.receiver)&.delete_prefix("::") == slot.owner
    end
    private_class_method :match_slot_write?

    # Strip `nil` from a concrete union type using `Results.arms`, returning nil
    # if it is not a nilable concrete type.
    # @rbs body: String
    #: (String) -> String?
    def self.strip_nil(body)
      arms = Results.arms(body)
      return nil if arms.empty? || !arms.include?("nil")

      rest = arms.reject { _1 == "nil" }
      return nil if rest.empty? || rest.any? { %w[untyped top bot void].include?(_1) }

      rest.join(" | ")
    end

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
    def self.single_required_param(defn)
      params = defn.parameters or return nil
      return nil unless params.requireds.size == 1 && params.optionals.empty? && params.rest.nil? &&
                        params.posts.empty? && params.keywords.empty? && params.keyword_rest.nil? && params.block.nil?

      req = params.requireds.first
      req.is_a?(Prism::RequiredParameterNode) ? req.name : nil
    end
    private_class_method :single_required_param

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

    # @rbs receiver: Prism::Node?
    # @rbs list_name: String
    #: (Prism::Node?, String) -> bool
    def self.receiver_is_list?(receiver, list_name)
      return false unless receiver.is_a?(Prism::CallNode) && receiver.name.to_s == list_name && receiver.arguments.nil? && receiver.block.nil?

      receiver.receiver.nil? || receiver.receiver.is_a?(Prism::SelfNode)
    end
    private_class_method :receiver_is_list?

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
