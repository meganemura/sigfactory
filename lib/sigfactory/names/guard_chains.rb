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
      return results if results.empty? || texts.empty? || runners.empty?

      trees = {} #: Hash[String, Prism::Node]
      texts.each do |path, source|
        parsed = Trees.of(source)
        return results unless parsed.success?

        trees[path] = parsed.value
      end

      return results if unsafe_world?(trees)

      all_classes = collect_all_classes(trees)
      # Reject ambiguous short constant names so lexical nesting can never be misresolved.
      return results if ambiguous_short_names?(all_classes)

      slots = discover_slots(all_classes)
      return results if slots.empty?

      guarded = guarded_actions(trees, all_classes, runners, slots, library_runs)
      return results if guarded.empty?

      changed = false
      next_results = results.map do |row|
        owner = row.owner&.delete_prefix("::")
        next row if row.singleton || !owner || !guarded.include?([owner, row.name])

        non_nil = strip_nil(row.body)
        next row unless non_nil

        changed = true
        row.with(body: non_nil)
      end
      changed ? next_results : results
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
      halt_name, flag_ivar = halt_info

      run_name = find_run(instance_defs, list_name, flag_ivar) or return nil

      # Require exactly those 4 methods on their exact sides (singleton vs instance).
      return nil unless singleton_defs.keys.sort == [list_name, register_name].sort
      return nil unless instance_defs.keys.sort == [halt_name, run_name].sort

      Facts::LibraryGuard.new(
        owner: full_name,
        register: register_name,
        list: list_name,
        halt: halt_name,
        run: run_name
      )
    end
    private_class_method :extract_runner

    # Collect `[singleton_defs, instance_defs]` at the top level of a class body.
    # @rbs body: Prism::Node?
    #: (Prism::Node?) -> [Hash[String, Prism::DefNode], Hash[String, Prism::DefNode]]?
    def self.collect_defs(body)
      return nil unless body.is_a?(Prism::StatementsNode)

      singletons = {} #: Hash[String, Prism::DefNode]
      instances = {} #: Hash[String, Prism::DefNode]
      body.body.each do |stmt|
        return nil unless stmt.is_a?(Prism::DefNode)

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
      end
      [singletons, instances]
    end
    private_class_method :collect_defs

    # Match `def self.<list> = @<ivar> ||= []`.
    # @rbs singletons: Hash[String, Prism::DefNode]
    #: (Hash[String, Prism::DefNode]) -> [String, Symbol]?
    def self.find_list_reader(singletons)
      found = nil #: [String, Symbol]?
      singletons.each do |name, defn|
        next unless no_params?(defn)

        stmt = sole_statement(defn.body) or next
        next unless stmt.is_a?(Prism::InstanceVariableOrWriteNode)
        next unless stmt.value.is_a?(Prism::ArrayNode) && stmt.value.elements.empty?

        return nil if found

        found = [name, stmt.name]
      end
      found
    end
    private_class_method :find_list_reader

    # Match `def self.<register>(step) = <list> << step`.
    # @rbs singletons: Hash[String, Prism::DefNode]
    # @rbs list_name: String
    #: (Hash[String, Prism::DefNode], String) -> String?
    def self.find_register(singletons, list_name)
      found = nil #: String?
      singletons.each do |name, defn|
        param = single_required_param(defn) or next
        stmt = sole_statement(defn.body) or next
        next unless stmt.is_a?(Prism::CallNode) && stmt.name == :<< && !stmt.block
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

    # Match `def <halt> = @<flag> = true`.
    # @rbs instances: Hash[String, Prism::DefNode]
    #: (Hash[String, Prism::DefNode]) -> [String, Symbol]?
    def self.find_halt(instances)
      found = nil #: [String, Symbol]?
      instances.each do |name, defn|
        next unless no_params?(defn)

        stmt = sole_statement(defn.body) or next
        next unless stmt.is_a?(Prism::InstanceVariableWriteNode) && stmt.value.is_a?(Prism::TrueNode)

        return nil if found

        found = [name, stmt.name]
      end
      found
    end
    private_class_method :find_halt

    # Match:
    #   def <run>(action)
    #     self.class.<list>.each { |step| send(step); return if @<flag> }
    #     send(action)
    #   end
    # @rbs instances: Hash[String, Prism::DefNode]
    # @rbs list_name: String
    # @rbs flag_ivar: Symbol
    #: (Hash[String, Prism::DefNode], String, Symbol) -> String?
    def self.find_run(instances, list_name, flag_ivar)
      found = nil #: String?
      instances.each do |name, defn|
        param = single_required_param(defn) or next
        body = defn.body
        next unless body.is_a?(Prism::StatementsNode) && body.body.size == 2

        next unless each_guard_loop?(body.body[0], list_name, flag_ivar)
        next unless bare_dispatch_call?(body.body[1], param)

        return nil if found

        found = name
      end
      found
    end
    private_class_method :find_run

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
      walk_nodes(node) do |cur|
        case cur
        when Prism::CallNode
          if cur.block || cur.name == writer_sym || cur.name == halt_sym || app_defs.include?(cur.name) || DYNAMIC.include?(cur.name)
            ok = false
          end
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
    #: (Prism::Node?, Hash[String, Array[Prism::ClassNode]]) -> bool
    def self.guaranteed_non_nil?(node, classes)
      case node
      when Prism::StringNode, Prism::IntegerNode, Prism::FloatNode, Prism::SymbolNode,
           Prism::TrueNode, Prism::FalseNode, Prism::ArrayNode, Prism::HashNode
        true
      when Prism::ParenthesesNode
        inner = sole_statement(node.body)
        guaranteed_non_nil?(inner, classes)
      when Prism::CallNode
        return false unless node.name == :new && node.block.nil?

        klass_name = const_name(node.receiver)&.delete_prefix("::") or return false
        nodes = classes[klass_name]
        return false unless nodes.size == 1

        klass = nodes.first
        # Require no superclass (or Object/BasicObject) so an inherited `self.new` cannot return nil.
        if klass.superclass
          sup = const_name(klass.superclass)&.delete_prefix("::")
          return false unless %w[Object BasicObject].include?(sup)
        end

        body = klass.body
        return true if body.nil?
        return false unless body.is_a?(Prism::StatementsNode)

        body.body.none? { |stmt| stmt.is_a?(Prism::DefNode) && stmt.receiver.is_a?(Prism::SelfNode) && stmt.name == :new }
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
