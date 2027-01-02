# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require "set"
require_relative "../trees"

module Sigfactory
  # Finds library class methods whose positional parameter is only stored to
  # compare against raised exceptions (never instantiated, raised, called with
  # unknown methods, or handed onward).
  #
  # Pure: Prism AST analysis over library texts only. Any unrecognized use,
  # reopening, dynamic dispatch, alias, or unsafe container read anywhere in
  # the library texts disqualifies the method so callers fall back to opening
  # the class's initialize.
  module CompareOnlyClasses
    Entry = Data.define(
      :owner, #: String
      :name, #: String
      :index, #: Integer
      :reader #: String?
    )

    CORE_NAMES = %w[
      Object BasicObject Kernel Module Class Hash Array
      Exception ArgumentError EOFError EncodingError FiberError FloatDomainError FrozenError IOError IndexError Interrupt KeyError LoadError LocalJumpError
      NameError NoMatchingPatternError NoMatchingPatternKeyError NoMemoryError NoMethodError NotImplementedError RangeError RegexpError RuntimeError ScriptError
      SecurityError SignalException StandardError StopIteration SyntaxError SystemExit SystemStackError ThreadError TypeError UncaughtThrowError ZeroDivisionError
    ].to_set.freeze #: Set[String]

    COMPARISONS = %i[=== == != equal? eql? < <= > >=].to_set.freeze #: Set[Symbol]
    HASH_READ_ONLY = %i[key? has_key? include? fetch []].to_set.freeze #: Set[Symbol]
    ARRAY_PREDS = %i[any? all? none?].to_set.freeze #: Set[Symbol]
    ARRAY_FINDS = %i[find detect].to_set.freeze #: Set[Symbol]
    FORBIDDEN_CALLS = %i[
      eval class_eval module_eval instance_eval instance_exec class_exec module_exec
      define_method define_singleton_method alias_method remove_method undef_method
      method public_method singleton_method
      instance_variable_get instance_variable_set remove_instance_variable
      class_variable_get class_variable_set const_get const_set
      extend prepend include
    ].to_set.freeze #: Set[Symbol]
    SEND_CALLS = %i[send public_send __send__].to_set.freeze #: Set[Symbol]
    CONTAINER_OPS = %i[=== == != equal? eql? < <= > >= keys fetch [] []= key? has_key? include? << find detect any? all? none? each new allocate exception raise fail].to_set.freeze #: Set[Symbol]

    Container = Data.define(
      :kind, #: Symbol
      :ivar, #: Symbol
      :reader, #: String?
      :slot #: Integer?
    )

    # Returns proven compare-only singleton method parameters from library texts.
    # @rbs texts: Hash[String, String]
    #: (Hash[String, String]) -> Array[Entry]
    def self.entries(texts)
      return [] if core_reopened?(texts)

      classes = collect_classes(texts)
      return [] if classes.empty?

      found = [] #: Array[Entry]
      classes.each do |owner, info|
        next if info[:unsafe]

        singles = info[:singles]
        instances = info[:instances]
        readers = extract_readers(singles)

        singles.each do |name, defs|
          next unless defs.size == 1

          mdef = defs.first
          next if mdef.parameters.nil? || mdef.body.nil?
          next unless simple_required_params?(mdef.parameters)

          params = mdef.parameters.requireds.filter_map { _1.name if _1.is_a?(Prism::RequiredParameterNode) }
          params.each_with_index do |param, idx|
            found_container = compare_only_container(param, mdef, owner, singles, instances, readers, texts)
            case found_container
            when false then next
            when Container then reader = found_container.reader
            else reader = nil
            end
            next if reader && reader_exposed_in_symbols?(texts, reader)

            found << Entry.new(owner:, name:, index: idx, reader: reader)
          end
        end
      end
      found.sort_by { [_1.owner, _1.name, _1.index] }
    end

    # @rbs texts: Hash[String, String]
    #: (Hash[String, String]) -> bool
    def self.core_reopened?(texts)
      texts.each_value do |text|
        parsed = Trees.of(text)
        return true unless parsed.success?

        stack = [[parsed.value, []]] #: Array[[Prism::Node, Array[String]]]
        while (node, nesting = stack.pop)
          case node
          when Prism::ClassNode, Prism::ModuleNode
            name = resolve_const(node.constant_path, nesting)
            return true if name.nil? || CORE_NAMES.include?(name)

            child_nesting = name.split("::")
            node.body&.compact_child_nodes&.each { stack << [_1, child_nesting] }
          when Prism::SingletonClassNode
            expr = node.expression
            if !expr.is_a?(Prism::SelfNode)
              resolved = resolve_const(expr, nesting)
              return true if resolved.nil? || CORE_NAMES.include?(resolved)
            end
            node.body&.compact_child_nodes&.each { stack << [_1, nesting] }
          when Prism::ConstantWriteNode
            return true if CORE_NAMES.include?(node.name.to_s)

            node.compact_child_nodes.each { stack << [_1, nesting] }
          when Prism::ConstantPathWriteNode
            target_name = resolve_const(node.target, nesting)
            return true if target_name.nil? || CORE_NAMES.include?(target_name)

            node.compact_child_nodes.each { stack << [_1, nesting] }
          when Prism::DefNode
            return true if CONTAINER_OPS.include?(node.name) && node.receiver.nil? && nesting.empty?

            node.compact_child_nodes.each { stack << [_1, nesting] }
          when Prism::CallNode
            if FORBIDDEN_CALLS.include?(node.name) && node.receiver
              recv = resolve_const(node.receiver, nesting)
              return true if recv && CORE_NAMES.include?(recv)
            end
            node.compact_child_nodes.each { stack << [_1, nesting] }
          when Prism::AliasMethodNode
            return true if nesting.empty?

            node.compact_child_nodes.each { stack << [_1, nesting] }
          else
            node.compact_child_nodes.each { stack << [_1, nesting] }
          end
        end
      end
      false
    end

    # @rbs texts: Hash[String, String]
    # @rbs reader: String
    #: (Hash[String, String], String) -> bool
    def self.reader_exposed_in_symbols?(texts, reader)
      texts.each_value do |text|
        parsed = Trees.of(text)
        return true unless parsed.success?

        stack = [parsed.value] #: Array[Prism::Node]
        while (cur = stack.pop)
          return true if cur.is_a?(Prism::SymbolNode) && cur.unescaped == reader
          return true if cur.is_a?(Prism::StringNode) && cur.unescaped == reader

          cur.compact_child_nodes.each { stack << _1 }
        end
      end
      false
    end

    # @rbs texts: Hash[String, String]
    #: (Hash[String, String]) -> Hash[String, { singles: Hash[String, Array[Prism::DefNode]], instances: Hash[String, Array[Prism::DefNode]], unsafe: bool }]
    def self.collect_classes(texts)
      classes = {} #: Hash[String, { singles: Hash[String, Array[Prism::DefNode]], instances: Hash[String, Array[Prism::DefNode]], unsafe: bool }]
      texts.each_value do |text|
        parsed = Trees.of(text)
        next unless parsed.success?

        walk_classes(parsed.value, [], classes)
      end
      classes
    end

    # @rbs node: Prism::Node
    # @rbs nesting: Array[String]
    # @rbs classes: Hash[String, { singles: Hash[String, Array[Prism::DefNode]], instances: Hash[String, Array[Prism::DefNode]], unsafe: bool }]
    #: (Prism::Node, Array[String], Hash[String, { singles: Hash[String, Array[Prism::DefNode]], instances: Hash[String, Array[Prism::DefNode]], unsafe: bool }]) -> void
    def self.walk_classes(node, nesting, classes)
      case node
      when Prism::ClassNode
        name = resolve_const(node.constant_path, nesting)
        return unless name

        info = (classes[name] ||= { singles: {}, instances: {}, unsafe: false })
        info[:unsafe] = true if node.superclass && !%w[Object StandardError Exception RuntimeError].include?(node.superclass.slice.delete_prefix("::"))
        child_nesting = name.split("::")
        scan_class_body(node.body, child_nesting, info, classes, singleton: false) if node.body
      when Prism::ModuleNode
        name = resolve_const(node.constant_path, nesting)
        return unless name

        child_nesting = name.split("::")
        node.body&.compact_child_nodes&.each { walk_classes(_1, child_nesting, classes) }
      else
        node.compact_child_nodes.each { walk_classes(_1, nesting, classes) }
      end
    end

    # @rbs node: Prism::Node
    # @rbs nesting: Array[String]
    # @rbs info: { singles: Hash[String, Array[Prism::DefNode]], instances: Hash[String, Array[Prism::DefNode]], unsafe: bool }
    # @rbs classes: Hash[String, { singles: Hash[String, Array[Prism::DefNode]], instances: Hash[String, Array[Prism::DefNode]], unsafe: bool }]
    # @rbs singleton: bool
    #: (Prism::Node, Array[String], { singles: Hash[String, Array[Prism::DefNode]], instances: Hash[String, Array[Prism::DefNode]], unsafe: bool }, Hash[String, { singles: Hash[String, Array[Prism::DefNode]], instances: Hash[String, Array[Prism::DefNode]], unsafe: bool }], singleton: bool) -> void
    def self.scan_class_body(node, nesting, info, classes, singleton:)
      case node
      when Prism::StatementsNode
        node.body.each { scan_class_body(_1, nesting, info, classes, singleton:) }
      when Prism::SingletonClassNode
        if node.expression.is_a?(Prism::SelfNode) && !singleton
          scan_class_body(node.body, nesting, info, classes, singleton: true) if node.body
        else
          info[:unsafe] = true
        end
      when Prism::DefNode
        is_single = singleton || node.receiver.is_a?(Prism::SelfNode)
        if is_single
          (info[:singles][node.name.to_s] ||= []) << node
        elsif node.receiver.nil?
          (info[:instances][node.name.to_s] ||= []) << node
        else
          info[:unsafe] = true
        end
        info[:unsafe] = true if node.name == :method_missing || node.name == :respond_to_missing?
        info[:unsafe] = true if contains_forbidden?(node.body, allow_self_send: !is_single)
      when Prism::ClassNode, Prism::ModuleNode
        info[:unsafe] = true
        walk_classes(node, nesting, classes)
      when Prism::CallNode
        info[:unsafe] = true if FORBIDDEN_CALLS.include?(node.name) || SEND_CALLS.include?(node.name) || %i[attr_reader attr_writer attr_accessor].include?(node.name)
      else
        info[:unsafe] = true
      end
    end

    # @rbs node: Prism::Node?
    # @rbs allow_self_send: bool
    #: (Prism::Node?, allow_self_send: bool) -> bool
    def self.contains_forbidden?(node, allow_self_send:)
      return false unless node

      stack = [node] #: Array[Prism::Node]
      while (cur = stack.pop)
        case cur
        when Prism::AliasMethodNode, Prism::AliasGlobalVariableNode
          return true
        when Prism::CallNode
          return true if FORBIDDEN_CALLS.include?(cur.name)

          if SEND_CALLS.include?(cur.name)
            return true unless allow_self_send && (cur.receiver.nil? || cur.receiver.is_a?(Prism::SelfNode))

            first_arg = cur.arguments&.arguments&.first
            return true if first_arg.is_a?(Prism::SymbolNode) && FORBIDDEN_CALLS.include?(first_arg.unescaped.to_sym)
            return true if first_arg.is_a?(Prism::StringNode) && FORBIDDEN_CALLS.include?(first_arg.unescaped.to_sym)
          end
        end
        cur.compact_child_nodes.each { stack << _1 }
      end
      false
    end

    # @rbs node: Prism::Node
    # @rbs nesting: Array[String]
    #: (Prism::Node, Array[String]) -> String?
    def self.resolve_const(node, nesting)
      case node
      when Prism::ConstantReadNode
        (nesting + [node.name.to_s]).join("::")
      when Prism::ConstantPathNode
        return node.name.to_s if node.parent.nil?

        parent = resolve_const(node.parent, nesting)
        parent && node.name ? "#{parent}::#{node.name}" : nil
      end
    end

    # @rbs singles: Hash[String, Array[Prism::DefNode]]
    #: (Hash[String, Array[Prism::DefNode]]) -> Hash[String, [Symbol, Symbol]]
    def self.extract_readers(singles)
      readers = {} #: Hash[String, [Symbol, Symbol]]
      singles.each do |name, defs|
        next unless defs.size == 1

        mdef = defs.first
        next if mdef.parameters || mdef.body.nil?

        stmt = single_stmt(mdef.body)
        next unless stmt.is_a?(Prism::InstanceVariableOrWriteNode)

        kind = if stmt.value.is_a?(Prism::HashNode) && stmt.value.elements.empty? then :hash
               elsif stmt.value.is_a?(Prism::ArrayNode) && stmt.value.elements.empty? then :array
               end
        readers[name] = [kind, stmt.name] if kind
      end
      readers
    end

    # @rbs params: Prism::ParametersNode
    #: (Prism::ParametersNode) -> bool
    def self.simple_required_params?(params)
      params.optionals.empty? && params.rest.nil? && params.posts.empty? &&
        params.keywords.empty? && params.keyword_rest.nil? && params.block.nil? &&
        params.requireds.all? { _1.is_a?(Prism::RequiredParameterNode) }
    end

    # @rbs body: Prism::Node
    #: (Prism::Node) -> Prism::Node?
    def self.single_stmt(body)
      return body.body.first if body.is_a?(Prism::StatementsNode) && body.body.size == 1

      body unless body.is_a?(Prism::StatementsNode)
    end

    # @rbs param: Symbol
    # @rbs mdef: Prism::DefNode
    # @rbs owner: String
    # @rbs singles: Hash[String, Array[Prism::DefNode]]
    # @rbs instances: Hash[String, Array[Prism::DefNode]]
    # @rbs readers: Hash[String, [Symbol, Symbol]]
    # @rbs texts: Hash[String, String]
    #: (Symbol, Prism::DefNode, String, Hash[String, Array[Prism::DefNode]], Hash[String, Array[Prism::DefNode]], Hash[String, [Symbol, Symbol]], Hash[String, String]) -> (Container | false | nil)
    def self.compare_only_container(param, mdef, owner, singles, instances, readers, texts)
      body = mdef.body or return false
      stmt = single_stmt(body) or return false

      touched = [] #: Array[Container]
      if stmt.is_a?(Prism::CallNode) && stmt.name == :[]=
        store = container_of(stmt.receiver, readers) or return false
        return false unless store.kind == :hash

        args = stmt.arguments&.arguments || []
        return false unless args.size == 2
        return false unless args[0].is_a?(Prism::LocalVariableReadNode) && args[0].name == param
        return false if reads_local?(args[1], param) || mentions_container?(args[1], store)

        touched << store
      elsif stmt.is_a?(Prism::CallNode) && stmt.name == :<<
        store = container_of(stmt.receiver, readers) or return false
        return false unless store.kind == :array

        args = stmt.arguments&.arguments || []
        return false unless args.size == 1

        elem = args[0]
        if elem.is_a?(Prism::LocalVariableReadNode) && elem.name == param
          touched << store
        elsif elem.is_a?(Prism::ArrayNode)
          slots = elem.elements.each_index.select { |i| elem.elements[i].is_a?(Prism::LocalVariableReadNode) && elem.elements[i].name == param }
          return false unless slots.size == 1
          return false if elem.elements.each_with_index.any? { |e, i| i != slots.first && reads_local?(e, param) }
          return false if mentions_container?(elem, store)

          touched << store.with(slot: slots.first)
        else
          return false
        end
      else
        return false unless body_only_compares?(body, param)
      end

      return false if touched.empty? && !reads_local?(body, param)
      return false unless touched.all? { |container| safe_container?(container, owner, mdef, singles, instances, texts) }

      touched.first
    end

    # @rbs node: Prism::Node?
    # @rbs readers: Hash[String, [Symbol, Symbol]]
    #: (Prism::Node?, Hash[String, [Symbol, Symbol]]) -> Container?
    def self.container_of(node, readers)
      return nil unless node

      if node.is_a?(Prism::InstanceVariableReadNode)
        pair = readers.values.find { _2 == node.name }
        pair ? Container.new(kind: pair[0], ivar: pair[1], reader: nil, slot: nil) : nil
      elsif node.is_a?(Prism::CallNode) && node.arguments.nil? && node.block.nil? && (node.receiver.nil? || node.receiver.is_a?(Prism::SelfNode))
        pair = readers[node.name.to_s]
        pair ? Container.new(kind: pair[0], ivar: pair[1], reader: node.name.to_s, slot: nil) : nil
      end
    end

    # @rbs node: Prism::Node?
    # @rbs param: Symbol
    # @rbs ignore: Prism::Node?
    #: (Prism::Node?, Symbol, ?ignore: Prism::Node?) -> bool
    def self.reads_local?(node, param, ignore: nil)
      return false unless node

      stack = [node] #: Array[Prism::Node]
      while (cur = stack.pop)
        unless cur.equal?(ignore)
          return true if cur.is_a?(Prism::LocalVariableReadNode) && cur.name == param
          return true if cur.is_a?(Prism::LocalVariableWriteNode) && cur.name == param
          return true if cur.is_a?(Prism::LocalVariableTargetNode) && cur.name == param
        end

        cur.compact_child_nodes.each { stack << _1 }
      end
      false
    end

    # @rbs node: Prism::Node?
    # @rbs container: Container
    #: (Prism::Node?, Container) -> bool
    def self.mentions_container?(node, container)
      return false unless node

      stack = [node] #: Array[Prism::Node]
      while (cur = stack.pop)
        return true if cur.is_a?(Prism::InstanceVariableReadNode) && cur.name == container.ivar
        return true if cur.is_a?(Prism::InstanceVariableWriteNode) && cur.name == container.ivar
        return true if container.reader && cur.is_a?(Prism::CallNode) && cur.name.to_s == container.reader

        cur.compact_child_nodes.each { stack << _1 }
      end
      false
    end

    # @rbs container: Container
    # @rbs owner: String
    # @rbs writer_def: Prism::DefNode
    # @rbs singles: Hash[String, Array[Prism::DefNode]]
    # @rbs instances: Hash[String, Array[Prism::DefNode]]
    # @rbs texts: Hash[String, String]
    #: (Container, String, Prism::DefNode, Hash[String, Array[Prism::DefNode]], Hash[String, Array[Prism::DefNode]], Hash[String, String]) -> bool
    def self.safe_container?(container, owner, writer_def, singles, instances, texts)
      reader_name = container.reader
      reader_def = reader_name ? singles[reader_name]&.first : nil

      # Every singleton and instance method of owner must only perform safe operations on container.
      all_defs = singles.values.flatten.map { [_1, true] } + instances.values.flatten.map { [_1, false] }
      allowed_nodes = all_defs.map(&:first)
      all_defs.each do |dnode, is_single|
        next if dnode.equal?(reader_def)
        next if dnode.equal?(writer_def)
        next unless dnode.body

        parents = build_parents(dnode.body)
        stack = [dnode.body] #: Array[Prism::Node]
        while (cur = stack.pop)
          if cur.is_a?(Prism::InstanceVariableWriteNode) || cur.is_a?(Prism::InstanceVariableOrWriteNode) ||
             cur.is_a?(Prism::InstanceVariableAndWriteNode) || cur.is_a?(Prism::InstanceVariableOperatorWriteNode)
            return false if cur.name == container.ivar
          elsif cur.is_a?(Prism::InstanceVariableReadNode) && cur.name == container.ivar
            return false unless is_single && safe_container_use?(cur, container, parents, dnode.body)
          elsif cur.is_a?(Prism::CallNode) && reader_name && cur.name.to_s == reader_name
            recv_ok = if is_single
                        cur.receiver.nil? || cur.receiver.is_a?(Prism::SelfNode) || cur.receiver.slice.delete_prefix("::") == owner
                      else
                        self_class?(cur.receiver) || cur.receiver&.slice&.delete_prefix("::") == owner
                      end
            return false unless recv_ok && cur.arguments.nil? && cur.block.nil?
            return false unless safe_container_use?(cur, container, parents, dnode.body)
          end
          cur.compact_child_nodes.each { stack << _1 }
        end
      end

      # No other code anywhere in the library texts may reference the reader,
      # the backing ivar, or dynamically inspect/subclass owner.
      texts.each_value do |text|
        parsed = Trees.of(text)
        return false unless parsed.success?

        stack = [parsed.value] #: Array[Prism::Node]
        while (cur = stack.pop)
          next if allowed_nodes.any? { cur.equal?(_1) }

          case cur
          when Prism::InstanceVariableReadNode, Prism::InstanceVariableWriteNode,
               Prism::InstanceVariableOrWriteNode, Prism::InstanceVariableAndWriteNode,
               Prism::InstanceVariableOperatorWriteNode
            return false if cur.name == container.ivar
          when Prism::CallNode
            return false if reader_name && cur.name.to_s == reader_name
          when Prism::ClassNode
            return false if cur.superclass&.slice&.delete_prefix("::") == owner
          end
          cur.compact_child_nodes.each { stack << _1 }
        end
      end
      true
    end

    # @rbs node: Prism::Node?
    #: (Prism::Node?) -> bool
    def self.self_class?(node)
      node.is_a?(Prism::CallNode) && node.name == :class && node.arguments.nil? && node.block.nil? &&
        (node.receiver.nil? || node.receiver.is_a?(Prism::SelfNode))
    end

    # @rbs root: Prism::Node
    #: (Prism::Node) -> Hash[Prism::Node, Prism::Node]
    def self.build_parents(root)
      parents = {} #: Hash[Prism::Node, Prism::Node]
      stack = [root] #: Array[Prism::Node]
      while (cur = stack.pop)
        cur.compact_child_nodes.each do |child|
          parents[child] = cur
          stack << child
        end
      end
      parents
    end

    # @rbs node: Prism::Node
    # @rbs container: Container
    # @rbs parents: Hash[Prism::Node, Prism::Node]
    # @rbs root: Prism::Node
    #: (Prism::Node, Container, Hash[Prism::Node, Prism::Node], Prism::Node) -> bool
    def self.safe_container_use?(node, container, parents, root)
      parent = parents[node]
      return false unless parent.is_a?(Prism::CallNode) && parent.receiver.equal?(node)

      if container.kind == :hash
        if parent.name == :keys && parent.arguments.nil? && parent.block.nil?
          splat = parents[parent]
          return splat.is_a?(Prism::SplatNode) && parents[splat].is_a?(Prism::RescueNode)
        end
        HASH_READ_ONLY.include?(parent.name) && parent.block.nil?
      else
        slot = container.slot
        if ARRAY_PREDS.include?(parent.name)
          parent.arguments.nil? && safe_block?(parent.block, slot)
        elsif parent.name == :each
          parent.arguments.nil? && safe_block?(parent.block, slot) && value_discarded?(parent, parents)
        elsif ARRAY_FINDS.include?(parent.name)
          parent.arguments.nil? && safe_block?(parent.block, slot) && safe_find_result?(parent, slot, parents, root)
        else
          false
        end
      end
    end

    # @rbs block: Prism::Node?
    # @rbs slot: Integer?
    #: (Prism::Node?, Integer?) -> bool
    def self.safe_block?(block, slot)
      return false unless block.is_a?(Prism::BlockNode) && block.body

      params = block.parameters
      return false unless params.is_a?(Prism::BlockParametersNode) && params.parameters && params.locals.empty?

      reqs = params.parameters.requireds
      target_param = if slot
                       return false unless params.parameters.optionals.empty? && params.parameters.rest.nil? && params.parameters.posts.empty? &&
                                         params.parameters.keywords.empty? && params.parameters.keyword_rest.nil? && params.parameters.block.nil?
                       return false if slot >= reqs.size

                       picked = reqs[slot]
                       return false unless picked.is_a?(Prism::RequiredParameterNode)

                       picked.name
                     else
                       first = reqs.first
                       return false unless reqs.size == 1 && first.is_a?(Prism::RequiredParameterNode)

                       first.name
                     end
      body_only_compares?(block.body, target_param)
    end

    # @rbs find_call: Prism::CallNode
    # @rbs slot: Integer?
    # @rbs parents: Hash[Prism::Node, Prism::Node]
    # @rbs root: Prism::Node
    #: (Prism::CallNode, Integer?, Hash[Prism::Node, Prism::Node], Prism::Node) -> bool
    def self.safe_find_result?(find_call, slot, parents, root)
      return true if value_discarded?(find_call, parents)

      parent = parents[find_call]
      if slot && parent.is_a?(Prism::MultiWriteNode) && parent.value.equal?(find_call)
        return false unless value_discarded?(parent, parents)
        return false unless parent.rest.nil? && parent.rights.empty? && slot < parent.lefts.size

        target = parent.lefts[slot]
        return false unless target.is_a?(Prism::LocalVariableTargetNode)

        return !reads_local?(root, target.name, ignore: target) || body_only_compares?(root, target.name, ignore_target: target)
      end
      false
    end

    # @rbs node: Prism::Node
    # @rbs parents: Hash[Prism::Node, Prism::Node]
    #: (Prism::Node, Hash[Prism::Node, Prism::Node]) -> bool
    def self.value_discarded?(node, parents)
      parent = parents[node]
      return true if parent.nil?
      return !parent.body.last.equal?(node) if parent.is_a?(Prism::StatementsNode)

      false
    end

    # @rbs body: Prism::Node
    # @rbs param: Symbol
    # @rbs ignore_target: Prism::Node?
    #: (Prism::Node, Symbol, ?ignore_target: Prism::Node?) -> bool
    def self.body_only_compares?(body, param, ignore_target: nil)
      parents = build_parents(body)
      saw = false
      stack = [body] #: Array[Prism::Node]
      while (cur = stack.pop)
        case cur
        when Prism::LocalVariableWriteNode, Prism::LocalVariableOrWriteNode,
             Prism::LocalVariableAndWriteNode, Prism::LocalVariableOperatorWriteNode
          return false if cur.name == param
        when Prism::LocalVariableTargetNode
          return false if cur.name == param && !cur.equal?(ignore_target)
        when Prism::LocalVariableReadNode
          if cur.name == param
            saw = true
            parent = parents[cur]
            # Require the tracked class to be the receiver so `evil === klass`
            # cannot invoke an arbitrary object's #=== and construct klass.
            return false unless parent.is_a?(Prism::CallNode) && COMPARISONS.include?(parent.name) && parent.block.nil? && parent.receiver.equal?(cur)
          end
        end
        cur.compact_child_nodes.each { stack << _1 }
      end
      saw
    end
  end
end
