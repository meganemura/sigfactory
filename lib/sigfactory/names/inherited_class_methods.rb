# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require_relative "../facts"
require_relative "../trees"

module Sigfactory
  # Detects library base classes whose `inherited` hook only appends each
  # subclass to a single private class-owned array that neither the library
  # nor the application reads or exposes. When verified, a subclass's class
  # methods can be checked by UnsharedObjects as class-only kept families
  # (still rejecting any direct handoff of the subclass constant or any read
  # of the base class's list).
  module InheritedClassMethods
    MUTATORS = %w[eval module_eval class_eval instance_eval class_exec module_exec instance_exec
                  send __send__ public_send define_method define_singleton_method alias_method
                  remove_method undef_method redefine_method include prepend extend
                  instance_variable_get instance_variable_set class_variable_get class_variable_set
                  const_get const_set remove_const method public_method singleton_method
                  instance_method public_instance_method set_trace_func trace_var
                  subclasses descendants refine using].to_set.freeze #: Set[String]
    PUSH_METHODS = %i[<< push append].freeze #: Array[Symbol]
    HOOK_AND_PUSH = %w[<< push append inherited].freeze #: Array[String]
    CORE_OWNERS = %w[Module Class Object Kernel BasicObject Array].freeze #: Array[String]
    FORBIDDEN_CONSTS = %w[ObjectSpace TracePoint].freeze #: Array[String]

    # @rbs texts: Hash[String, String] -- library source texts by path
    #: (Hash[String, String]) -> Array[Facts::LibraryBase]
    def self.bases(texts)
      candidates = {} #: Hash[String, [Facts::LibraryBase, Set[Integer]]]
      seen_classes = Hash.new { |h, k| h[k] = 0 } #: Hash[String, Integer]
      all_roots = [] #: Array[Prism::Node]
      blocked = Set.new #: Set[String]
      aliased_names = Set.new #: Set[String]

      texts.each_value do |text|
        parsed = Trees.of(text)
        return [] unless parsed.success?

        root = parsed.value
        return [] if unsafe_library?(root)

        all_roots << root
        collect_aliases(root, aliased_names)
        collect_bases(root, [], true, candidates, seen_classes, blocked)
      end

      return [] if aliased_names.any? { CORE_OWNERS.include?(_1) || candidates.key?(_1) }

      candidates.each_value.filter_map do |base, accepted_ids|
        next if blocked.include?(base.name) || seen_classes[base.name] != 1
        next unless storage_isolated?(all_roots, base, accepted_ids)

        base
      end.sort_by(&:name)
    end

    # @rbs texts: Hash[String, String] -- all app texts visible to UnsharedObjects
    # @rbs bases: Array[Facts::LibraryBase]
    #: (Hash[String, String], Array[Facts::LibraryBase]) -> Set[String]
    def self.safe_bases(texts, bases)
      return Set.new if bases.empty?

      readers = bases.map(&:reader).to_set
      names = bases.map(&:name).to_set
      storages = bases.map(&:storage).to_set
      prefilter = ["inherited", "alias", "undef", "TracePoint", "set_trace_func", "trace_var", "method",
                   "<<", "push", "append", "ObjectSpace", "refine", "using",
                   *readers, *names, *storages, *MUTATORS].uniq
      texts.each_value do |text|
        next unless prefilter.any? { text.include?(_1) }

        parsed = Trees.of(text)
        return Set.new unless parsed.success?

        return Set.new if app_reads_or_mutates?(parsed.value, names, readers, storages)
      end
      names
    end

    # @rbs node: Prism::Node?
    #: (Prism::Node?) -> String?
    def self.normalized_const(node)
      case node
      when Prism::ConstantReadNode then node.name.to_s
      when Prism::ConstantPathNode
        tail = node.name.to_s
        return tail if node.parent.nil?

        head = normalized_const(node.parent)
        head ? "#{head}::#{tail}" : nil
      end
    end

    # @rbs root: Prism::Node
    # @rbs out: Set[String]
    #: (Prism::Node, Set[String]) -> void
    def self.collect_aliases(root, out)
      pending = [root] #: Array[Prism::Node]
      while (node = pending.pop)
        if node.is_a?(Prism::ConstantWriteNode)
          rhs = normalized_const(node.value)
          out << rhs if rhs
        end
        pending.concat(node.compact_child_nodes)
      end
    end

    # @rbs root: Prism::Node
    #: (Prism::Node) -> bool
    def self.unsafe_library?(root)
      pending = [[root, []]] #: Array[[Prism::Node, Array[String]]]
      while (pair = pending.pop)
        node, nesting = pair
        case node
        when Prism::ClassNode, Prism::ModuleNode
          pending << [node.superclass, nesting] if node.is_a?(Prism::ClassNode) && node.superclass
          pending << [node.constant_path, nesting]
          seg = normalized_const(node.constant_path)
          return true if seg.nil?

          inner = node.constant_path.is_a?(Prism::ConstantPathNode) && node.constant_path.parent.nil? ? [seg] : [*nesting, *seg.split("::")]
          pending << [node.body, inner] if node.body
          next
        when Prism::SingletonClassNode
          expr = normalized_const(node.expression)
          if expr && CORE_OWNERS.include?(expr)
            return true
          elsif !node.expression.is_a?(Prism::SelfNode) && node.body && defines_hook_or_push?(node.body)
            return true
          end
        when Prism::DefNode
          full = nesting.join("::")
          dname = node.name.to_s
          return true if CORE_OWNERS.include?(full) && HOOK_AND_PUSH.include?(dname)
          return true if !node.receiver.nil? && !node.receiver.is_a?(Prism::SelfNode) && HOOK_AND_PUSH.include?(dname)
        when Prism::CallNode
          return true if MUTATORS.include?(node.name.to_s)
        when Prism::AliasMethodNode, Prism::UndefNode
          return true
        when Prism::ConstantReadNode
          return true if FORBIDDEN_CONSTS.include?(node.name.to_s)
        when Prism::ConstantPathNode
          return true if FORBIDDEN_CONSTS.include?(node.name.to_s)
        end
        node.compact_child_nodes.each { pending << [_1, nesting] }
      end
      false
    end

    # @rbs body: Prism::Node
    #: (Prism::Node) -> bool
    def self.defines_hook_or_push?(body)
      pending = [body] #: Array[Prism::Node]
      while (node = pending.pop)
        return true if node.is_a?(Prism::DefNode) && HOOK_AND_PUSH.include?(node.name.to_s)

        pending.concat(node.compact_child_nodes)
      end
      false
    end

    # @rbs node: Prism::Node
    # @rbs nesting: Array[String]
    # @rbs direct: bool
    # @rbs candidates: Hash[String, [Facts::LibraryBase, Set[Integer]]]
    # @rbs seen_classes: Hash[String, Integer]
    # @rbs blocked: Set[String]
    #: (Prism::Node, Array[String], bool, Hash[String, [Facts::LibraryBase, Set[Integer]]], Hash[String, Integer], Set[String]) -> void
    def self.collect_bases(node, nesting, direct, candidates, seen_classes, blocked)
      case node
      when Prism::ProgramNode
        collect_bases(node.statements, nesting, direct, candidates, seen_classes, blocked)
      when Prism::StatementsNode
        node.body.each { collect_bases(_1, nesting, direct, candidates, seen_classes, blocked) }
      when Prism::ClassNode
        seg = normalized_const(node.constant_path) or return
        inner = node.constant_path.is_a?(Prism::ConstantPathNode) && node.constant_path.parent.nil? ? [seg] : [*nesting, *seg.split("::")]
        owner = inner.join("::")
        seen_classes[owner] += 1
        plain_super = node.superclass.nil? || normalized_const(node.superclass) == "Object"
        if direct && plain_super && node.body && seen_classes[owner] == 1
          parsed = extract_base(owner, node.body)
          if parsed
            candidates[owner] = parsed
          elsif defines_inherited?(node.body)
            blocked << owner
          end
        else
          blocked << owner if seen_classes[owner] > 1 || (node.body && defines_inherited?(node.body))
        end
        collect_bases(node.body, inner, direct, candidates, seen_classes, blocked) if node.body
      when Prism::ModuleNode
        seg = normalized_const(node.constant_path) or return
        inner = node.constant_path.is_a?(Prism::ConstantPathNode) && node.constant_path.parent.nil? ? [seg] : [*nesting, *seg.split("::")]
        collect_bases(node.body, inner, direct, candidates, seen_classes, blocked) if node.body
      else
        node.compact_child_nodes.each { collect_bases(_1, nesting, false, candidates, seen_classes, blocked) }
      end
    end

    # @rbs body: Prism::Node
    #: (Prism::Node) -> bool
    def self.defines_inherited?(body)
      pending = [body] #: Array[Prism::Node]
      while (node = pending.pop)
        return true if node.is_a?(Prism::DefNode) && node.name == :inherited

        pending.concat(node.compact_child_nodes)
      end
      false
    end

    # @rbs owner: String
    # @rbs body: Prism::Node
    #: (String, Prism::Node) -> [Facts::LibraryBase, Set[Integer]]?
    def self.extract_base(owner, body)
      stmts = body.is_a?(Prism::StatementsNode) ? body.body : [body]
      class_defs = [] #: Array[Prism::DefNode]
      init_vars = [] #: Array[String]

      stmts.each do |stmt|
        case stmt
        when Prism::DefNode
          return nil unless stmt.receiver.is_a?(Prism::SelfNode)

          class_defs << stmt
        when Prism::SingletonClassNode
          return nil unless stmt.expression.is_a?(Prism::SelfNode)

          sbody = stmt.body or next
          sstmts = sbody.is_a?(Prism::StatementsNode) ? sbody.body : [sbody]
          sstmts.each do |s|
            return nil unless s.is_a?(Prism::DefNode) && s.receiver.nil?

            class_defs << s
          end
        when Prism::InstanceVariableWriteNode
          return nil unless empty_array?(stmt.value)

          init_vars << stmt.name.to_s
        when Prism::ClassVariableWriteNode
          return nil unless empty_array?(stmt.value)

          init_vars << stmt.name.to_s
        else
          return nil
        end
      end

      inherited_defs = class_defs.select { _1.name == :inherited }
      return nil unless inherited_defs.size == 1

      other_defs = class_defs.reject { _1.name == :inherited }
      return nil unless other_defs.size == 1

      reader_def = other_defs.first or return nil
      reader_name = reader_def.name.to_s
      storage = reader_storage(reader_def) or return nil
      return nil unless init_vars.empty? || init_vars == [storage]
      return nil unless valid_inherited?(inherited_defs.first, owner, reader_name, storage)

      accepted_ids = Set[inherited_defs.first.object_id, reader_def.object_id]
      [Facts::LibraryBase.new(name: owner, reader: reader_name, storage: storage), accepted_ids]
    end

    # @rbs node: Prism::Node?
    #: (Prism::Node?) -> bool
    def self.empty_array?(node) = node.is_a?(Prism::ArrayNode) && node.elements.empty?

    # @rbs defn: Prism::DefNode
    #: (Prism::DefNode) -> String?
    def self.reader_storage(defn)
      return nil if defn.parameters

      stmt = single_stmt(defn.body) or return nil
      case stmt
      when Prism::InstanceVariableReadNode then stmt.name.to_s
      when Prism::ClassVariableReadNode then stmt.name.to_s
      when Prism::InstanceVariableOrWriteNode
        empty_array?(stmt.value) ? stmt.name.to_s : nil
      when Prism::ClassVariableOrWriteNode
        empty_array?(stmt.value) ? stmt.name.to_s : nil
      end
    end

    # @rbs defn: Prism::DefNode
    # @rbs owner: String
    # @rbs reader_name: String
    # @rbs storage: String
    #: (Prism::DefNode, String, String, String) -> bool
    def self.valid_inherited?(defn, owner, reader_name, storage)
      params = defn.parameters or return false
      return false unless params.requireds.size == 1 && params.optionals.empty? && params.rest.nil? &&
                          params.posts.empty? && params.keywords.empty? && params.keyword_rest.nil? && params.block.nil?

      req = params.requireds.first
      return false unless req.is_a?(Prism::RequiredParameterNode)

      param_name = req.name.to_s
      body = defn.body or return false
      stmts = body.is_a?(Prism::StatementsNode) ? body.body : [body]
      return false unless stmts.size.between?(1, 2)

      supers = 0
      pushes = 0
      stmts.each do |stmt|
        if stmt.is_a?(Prism::ForwardingSuperNode)
          supers += 1
        elsif push_to_list?(stmt, owner, reader_name, storage, param_name)
          pushes += 1
        else
          return false
        end
      end
      pushes == 1 && supers <= 1
    end

    # @rbs stmt: Prism::Node
    # @rbs owner: String
    # @rbs reader_name: String
    # @rbs storage: String
    # @rbs param_name: String
    #: (Prism::Node, String, String, String, String) -> bool
    def self.push_to_list?(stmt, owner, reader_name, storage, param_name)
      return false unless stmt.is_a?(Prism::CallNode) && PUSH_METHODS.include?(stmt.name) && stmt.block.nil?

      args = stmt.arguments&.arguments || []
      return false unless args.size == 1

      arg = args.first
      return false unless arg.is_a?(Prism::LocalVariableReadNode) && arg.name.to_s == param_name

      recv = stmt.receiver
      return true if recv.is_a?(Prism::InstanceVariableReadNode) && recv.name.to_s == storage
      return true if recv.is_a?(Prism::ClassVariableReadNode) && recv.name.to_s == storage
      return false unless recv.is_a?(Prism::CallNode) && recv.name.to_s == reader_name && recv.arguments.nil? && recv.block.nil?

      target = recv.receiver
      target.nil? || target.is_a?(Prism::SelfNode) || normalized_const(target) == owner
    end

    # Verifies no other node in any library file reads, writes, or calls
    # `base.storage` or `base.reader` outside the exact accepted DefNodes.
    # @rbs roots: Array[Prism::Node]
    # @rbs base: Facts::LibraryBase
    # @rbs accepted_ids: Set[Integer]
    #: (Array[Prism::Node], Facts::LibraryBase, Set[Integer]) -> bool
    def self.storage_isolated?(roots, base, accepted_ids)
      roots.each do |root|
        pending = [[root, []]] #: Array[[Prism::Node, Array[String]]]
        while (pair = pending.pop)
          node, nesting = pair
          case node
          when Prism::ClassNode, Prism::ModuleNode
            seg = normalized_const(node.constant_path) or return false
            inner = node.constant_path.is_a?(Prism::ConstantPathNode) && node.constant_path.parent.nil? ? [seg] : [*nesting, *seg.split("::")]
            pending << [node.body, inner] if node.body
            next
          when Prism::SingletonClassNode
            pending << [node.body, nesting] if node.body
            next
          when Prism::DefNode
            next if accepted_ids.include?(node.object_id)
            return false if [base.reader, "inherited"].include?(node.name.to_s)
          when Prism::InstanceVariableWriteNode, Prism::ClassVariableWriteNode
            if node.name.to_s == base.storage
              return false unless nesting.join("::") == base.name && empty_array?(node.value)
            end
          when Prism::InstanceVariableReadNode, Prism::ClassVariableReadNode,
               Prism::InstanceVariableOrWriteNode, Prism::ClassVariableOrWriteNode,
               Prism::InstanceVariableAndWriteNode, Prism::ClassVariableAndWriteNode,
               Prism::InstanceVariableOperatorWriteNode, Prism::ClassVariableOperatorWriteNode
            return false if node.name.to_s == base.storage
          when Prism::CallNode
            return false if node.name.to_s == base.reader
          when Prism::SymbolNode, Prism::StringNode
            return false if node.unescaped == base.reader || node.unescaped == base.storage
          when Prism::InterpolatedSymbolNode
            return false
          end
          node.compact_child_nodes.each { pending << [_1, nesting] }
        end
      end
      true
    end

    # @rbs root: Prism::Node
    # @rbs names: Set[String]
    # @rbs readers: Set[String]
    # @rbs storages: Set[String]
    #: (Prism::Node, Set[String], Set[String], Set[String]) -> bool
    def self.app_reads_or_mutates?(root, names, readers, storages)
      pending = [[root, []]] #: Array[[Prism::Node, Array[String]]]
      while (pair = pending.pop)
        node, nesting = pair
        case node
        when Prism::ClassNode, Prism::ModuleNode
          pending << [node.superclass, nesting] if node.is_a?(Prism::ClassNode) && node.superclass
          seg = normalized_const(node.constant_path)
          return true if seg.nil?

          inner = node.constant_path.is_a?(Prism::ConstantPathNode) && node.constant_path.parent.nil? ? [seg] : [*nesting, *seg.split("::")]
          return true if names.include?(inner.join("::"))

          pending << [node.body, inner] if node.body
          next
        when Prism::DefNode
          full = nesting.join("::")
          dname = node.name.to_s
          return true if dname == "inherited" || readers.include?(dname)
          return true if CORE_OWNERS.include?(full) && HOOK_AND_PUSH.include?(dname)
          return true if !node.receiver.nil? && !node.receiver.is_a?(Prism::SelfNode) && HOOK_AND_PUSH.include?(dname)
        when Prism::CallNode
          cname = node.name.to_s
          return true if readers.include?(cname) || MUTATORS.include?(cname)
        when Prism::AliasMethodNode, Prism::UndefNode
          return true
        when Prism::ConstantWriteNode
          rhs = normalized_const(node.value)
          return true if names.include?(node.name.to_s) || (rhs && (names.include?(rhs) || CORE_OWNERS.include?(rhs)))
        when Prism::ConstantReadNode
          return true if FORBIDDEN_CONSTS.include?(node.name.to_s)
        when Prism::ConstantPathNode
          return true if FORBIDDEN_CONSTS.include?(node.name.to_s)
        when Prism::SymbolNode, Prism::StringNode
          return true if readers.include?(node.unescaped) || storages.include?(node.unescaped) || node.unescaped == "inherited"
        when Prism::InterpolatedSymbolNode
          return true
        when Prism::InstanceVariableReadNode, Prism::InstanceVariableWriteNode,
             Prism::InstanceVariableOrWriteNode, Prism::InstanceVariableAndWriteNode,
             Prism::InstanceVariableOperatorWriteNode,
             Prism::ClassVariableReadNode, Prism::ClassVariableWriteNode,
             Prism::ClassVariableOrWriteNode, Prism::ClassVariableAndWriteNode,
             Prism::ClassVariableOperatorWriteNode
          return true if storages.include?(node.name.to_s)
        end
        node.compact_child_nodes.each { pending << [_1, nesting] }
      end
      false
    end

    # @rbs body: Prism::Node?
    #: (Prism::Node?) -> Prism::Node?
    def self.single_stmt(body)
      return nil unless body
      return body.body.size == 1 ? body.body.first : nil if body.is_a?(Prism::StatementsNode)

      body
    end
  end
end
