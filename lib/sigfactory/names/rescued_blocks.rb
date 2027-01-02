# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require_relative "../facts"
require_relative "../trees"

module Sigfactory
  # Detects library methods that return the value of their block and return
  # nil only when rescuing a specific exception class (for example `Row.together`
  # rescuing `Undo`). Also verifies whether an app neither raises/references
  # that exception nor exits a call's block early with `next`/`break`, passes
  # a block variable, or redefines the method or its forwarding helper.
  module RescuedBlocks
    MUTATORS = %w[eval module_eval class_eval instance_eval class_exec module_exec instance_exec
                  send __send__ public_send define_method define_singleton_method alias_method
                  remove_method undef_method redefine_method include prepend extend
                  const_get const_set remove_const constantize safe_constantize
                  subclasses descendants require load require_relative
                  method public_method singleton_method instance_method public_instance_method
                  refine using].to_set.freeze #: Set[String]
    ERROR_BYPASS = %w[eval module_eval class_eval instance_eval class_exec module_exec instance_exec
                      send __send__ public_send const_get constantize safe_constantize
                      subclasses descendants require load TracePoint ObjectSpace].to_set.freeze #: Set[String]
    CALL_BYPASS = %w[eval module_eval class_eval instance_eval class_exec module_exec instance_exec
                     send __send__ public_send define_method define_singleton_method alias_method
                     remove_method undef_method redefine_method include prepend extend
                     refine using method public_method singleton_method instance_method
                     public_instance_method attr attr_reader attr_writer attr_accessor
                     delegate def_delegator def_delegators].to_set.freeze #: Set[String]

    BodyCall = Data.define(
      :path, #: String
      :line, #: Integer
      :name, #: String
      :call_name, #: String
      :call_line, #: Integer
      :owner, #: String
      :singleton #: bool
    )

    # @rbs texts: Hash[String, String] -- library source texts by path
    #: (Hash[String, String]) -> Array[Facts::LibraryBlock]
    def self.blocks(texts)
      found = [] #: Array[[Facts::LibraryBlock, Set[Integer]]]
      seen_defs = Hash.new { |h, k| h[k] = 0 } #: Hash[[String, String, bool], Integer]
      blocked = Set.new #: Set[[String, String, bool]]
      all_roots = [] #: Array[Prism::Node]

      texts.each_value do |text|
        parsed = Trees.of(text)
        return [] unless parsed.success?

        root = parsed.value
        return [] if unsafe_library?(root)

        all_roots << root
        collect_blocks(root, [], false, true, seen_defs, found, blocked)
      end

      found.filter_map do |blk, error_node_ids|
        key = [blk.owner, blk.name, blk.singleton] #: [String, String, bool]
        next if blocked.include?(key) || seen_defs[key] != 1

        if (helper = blk.helper)
          hkey = [blk.owner, helper, blk.singleton] #: [String, String, bool]
          next if blocked.include?(hkey) || seen_defs[hkey] != 1
        end

        next unless error_isolated_in_library?(all_roots, blk.error, error_node_ids)

        blk
      end.sort_by { [_1.owner, _1.name, _1.singleton ? 1 : 0] }
    end

    # @rbs texts: Hash[String, String]
    # @rbs blocks: Array[Facts::LibraryBlock]
    #: (Hash[String, String], Array[Facts::LibraryBlock]) -> Array[Facts::LibraryBlock]
    def self.safe_blocks(texts, blocks)
      return [] if blocks.empty?

      blocks.select do |blk|
        safe_error?(texts, blk.error) &&
          safe_calls?(texts, blk.name) &&
          no_app_redef?(texts, blk.name) &&
          (blk.helper.nil? || no_app_redef?(texts, blk.helper.to_s))
      end
    end

    # Whether no app text names, raises, or dynamically resolves `error`.
    # @rbs texts: Hash[String, String]
    # @rbs error: String
    #: (Hash[String, String], String) -> bool
    def self.safe_error?(texts, error)
      short = error.split("::").last.to_s
      return false if short.empty?

      texts.each_value do |text|
        next unless text.include?(short) || ERROR_BYPASS.any? { text.include?(_1) }

        parsed = Trees.of(text)
        return false unless parsed.success?

        pending = [parsed.value] #: Array[Prism::Node]
        while (node = pending.pop)
          case node
          when Prism::ConstantReadNode, Prism::ConstantPathNode
            return false if node.name.to_s == short || ERROR_BYPASS.include?(node.name.to_s)
          when Prism::CallNode
            return false if ERROR_BYPASS.include?(node.name.to_s)
          when Prism::StringNode, Prism::SymbolNode
            return false if node.unescaped.include?(short)
          end
          pending.concat(node.compact_child_nodes)
        end
      end
      true
    end

    # Whether every call to `method_name` passes a literal block with no
    # `next`/`break` exiting that block and no forwarding `...` or `&blk`.
    # @rbs texts: Hash[String, String]
    # @rbs method_name: String
    #: (Hash[String, String], String) -> bool
    def self.safe_calls?(texts, method_name)
      target = method_name.to_sym
      texts.each_value do |text|
        next unless text.include?(method_name)

        parsed = Trees.of(text)
        return false unless parsed.success?

        pending = [parsed.value] #: Array[Prism::Node]
        while (node = pending.pop)
          if node.is_a?(Prism::DefNode) && node.name == target
            return false
          elsif node.is_a?(Prism::CallNode) && node.name == target
            blk = node.block
            return false if blk.is_a?(Prism::BlockArgumentNode)
            return false if blk.is_a?(Prism::BlockNode) && early_exit?(blk.body)
            return false if (node.arguments&.arguments || []).any? { _1.is_a?(Prism::ForwardingArgumentsNode) }
          end
          pending.concat(node.compact_child_nodes)
        end
      end
      true
    end

    # @rbs texts: Hash[String, String]
    # @rbs method_name: String
    #: (Hash[String, String], String) -> bool
    def self.no_app_redef?(texts, method_name)
      texts.each_value do |text|
        next unless text.include?(method_name) || CALL_BYPASS.any? { text.include?(_1) } ||
                    text.include?("alias_method") || text.include?("undef") || text.include?("alias ")

        parsed = Trees.of(text)
        return false unless parsed.success?

        pending = [parsed.value] #: Array[Prism::Node]
        while (node = pending.pop)
          case node
          when Prism::DefNode
            return false if node.name.to_s == method_name
          when Prism::AliasMethodNode, Prism::UndefNode
            return false
          when Prism::CallNode
            return false if CALL_BYPASS.include?(node.name.to_s)
          end
          pending.concat(node.compact_child_nodes)
        end
      end
      true
    end

    # Defs whose body is a single implicit-self call to one of `blocks` with a
    # literal block and no arguments. Calls sharing a line are skipped.
    # @rbs texts: Hash[String, String]
    # @rbs blocks: Array[Facts::LibraryBlock]
    #: (Hash[String, String], Array[Facts::LibraryBlock]) -> Array[BodyCall]
    def self.body_calls(texts, blocks)
      return [] if blocks.empty?

      by_name = blocks.group_by(&:name)
      found = [] #: Array[BodyCall]
      texts.each do |path, text|
        next unless by_name.keys.any? { text.include?(_1) }

        parsed = Trees.of(text)
        next unless parsed.success?

        walk_body_calls(parsed.value, [], false, path, by_name, found)
      end
      line_counts = found.map { [_1.path, _1.call_line, _1.call_name] }.tally
      found.select { line_counts.fetch([_1.path, _1.call_line, _1.call_name], 0) == 1 }
    end

    # @rbs node: Prism::Node
    # @rbs nesting: Array[String]
    # @rbs in_singleton: bool
    # @rbs path: String
    # @rbs by_name: Hash[String, Array[Facts::LibraryBlock]]
    # @rbs found: Array[BodyCall]
    #: (Prism::Node, Array[String], bool, String, Hash[String, Array[Facts::LibraryBlock]], Array[BodyCall]) -> void
    def self.walk_body_calls(node, nesting, in_singleton, path, by_name, found)
      case node
      when Prism::ClassNode, Prism::ModuleNode
        seg = normalized_const(node.constant_path) or return
        inner = node.constant_path.is_a?(Prism::ConstantPathNode) && node.constant_path.parent.nil? ? [seg] : [*nesting, *seg.split("::")]
        walk_body_calls(node.body, inner, false, path, by_name, found) if node.body
      when Prism::SingletonClassNode
        walk_body_calls(node.body, nesting, node.expression.is_a?(Prism::SelfNode), path, by_name, found) if node.body
      when Prism::DefNode
        singleton = in_singleton || node.receiver.is_a?(Prism::SelfNode)
        body = single_stmt(node.body)
        if body.is_a?(Prism::CallNode) && body.receiver.nil? && body.arguments.nil? && body.block.is_a?(Prism::BlockNode)
          matches = by_name[body.name.to_s]
          if matches && matches.size == 1 && matches.first.singleton == singleton
            blk = matches.first
            found << BodyCall.new(
              path:, line: node.location.start_line, name: node.name.to_s,
              call_name: body.name.to_s, call_line: body.location.start_line,
              owner: blk.owner, singleton: blk.singleton
            )
          end
        end
      else
        node.compact_child_nodes.each { walk_body_calls(_1, nesting, in_singleton, path, by_name, found) }
      end
    end

    # @rbs root: Prism::Node
    #: (Prism::Node) -> bool
    def self.unsafe_library?(root)
      pending = [root] #: Array[Prism::Node]
      while (node = pending.pop)
        case node
        when Prism::CallNode
          return true if MUTATORS.include?(node.name.to_s)
        when Prism::AliasMethodNode, Prism::UndefNode, Prism::SuperNode, Prism::ForwardingSuperNode
          return true
        when Prism::DefNode
          return true if !node.receiver.nil? && !node.receiver.is_a?(Prism::SelfNode)
        when Prism::SingletonClassNode
          return true unless node.expression.is_a?(Prism::SelfNode)
        when Prism::ConstantReadNode, Prism::ConstantPathNode
          return true if ERROR_BYPASS.include?(node.name.to_s)
        end
        pending.concat(node.compact_child_nodes)
      end
      false
    end

    # @rbs node: Prism::Node
    # @rbs nesting: Array[String]
    # @rbs in_singleton: bool
    # @rbs direct: bool
    # @rbs seen_defs: Hash[[String, String, bool], Integer]
    # @rbs found: Array[[Facts::LibraryBlock, Set[Integer]]]
    # @rbs blocked: Set[[String, String, bool]]
    #: (Prism::Node, Array[String], bool, bool, Hash[[String, String, bool], Integer], Array[[Facts::LibraryBlock, Set[Integer]]], Set[[String, String, bool]]) -> void
    def self.collect_blocks(node, nesting, in_singleton, direct, seen_defs, found, blocked)
      case node
      when Prism::ProgramNode
        collect_blocks(node.statements, nesting, in_singleton, direct, seen_defs, found, blocked)
      when Prism::StatementsNode
        node.body.each { collect_blocks(_1, nesting, in_singleton, direct, seen_defs, found, blocked) }
      when Prism::ClassNode, Prism::ModuleNode
        seg = normalized_const(node.constant_path) or return
        inner = node.constant_path.is_a?(Prism::ConstantPathNode) && node.constant_path.parent.nil? ? [seg] : [*nesting, *seg.split("::")]
        if direct && node.body
          owner = inner.join("::")
          class_defs = [] #: Array[Prism::DefNode]
          inst_defs = [] #: Array[Prism::DefNode]
          stmts = node.body.is_a?(Prism::StatementsNode) ? node.body.body : [node.body]
          stmts.each do |stmt|
            case stmt
            when Prism::DefNode
              if stmt.receiver.is_a?(Prism::SelfNode)
                class_defs << stmt
              elsif stmt.receiver.nil?
                inst_defs << stmt
              end
            when Prism::SingletonClassNode
              next unless stmt.expression.is_a?(Prism::SelfNode) && stmt.body

              sstmts = stmt.body.is_a?(Prism::StatementsNode) ? stmt.body.body : [stmt.body]
              sstmts.each do |s|
                if s.is_a?(Prism::DefNode) && s.receiver.nil?
                  class_defs << s
                else
                  collect_blocks(s, inner, true, false, seen_defs, found, blocked)
                end
              end
            else
              collect_blocks(stmt, inner, false, false, seen_defs, found, blocked)
            end
          end
          scan_def_group(owner, true, class_defs, seen_defs, found, blocked)
          scan_def_group(owner, false, inst_defs, seen_defs, found, blocked)
        else
          collect_blocks(node.body, inner, false, direct, seen_defs, found, blocked) if node.body
        end
      when Prism::SingletonClassNode
        collect_blocks(node.body, nesting, true, false, seen_defs, found, blocked) if node.body
      when Prism::DefNode
        unless direct
          owner = nesting.join("::")
          singleton = in_singleton || node.receiver.is_a?(Prism::SelfNode)
          blocked << [owner, node.name.to_s, singleton]
        end
      else
        node.compact_child_nodes.each { collect_blocks(_1, nesting, in_singleton, false, seen_defs, found, blocked) }
      end
    end

    # @rbs owner: String
    # @rbs singleton: bool
    # @rbs defs: Array[Prism::DefNode]
    # @rbs seen_defs: Hash[[String, String, bool], Integer]
    # @rbs found: Array[[Facts::LibraryBlock, Set[Integer]]]
    # @rbs blocked: Set[[String, String, bool]]
    #: (String, bool, Array[Prism::DefNode], Hash[[String, String, bool], Integer], Array[[Facts::LibraryBlock, Set[Integer]]], Set[[String, String, bool]]) -> void
    def self.scan_def_group(owner, singleton, defs, seen_defs, found, blocked)
      by_name = defs.group_by { _1.name.to_s }
      defs.each do |defn|
        name = defn.name.to_s
        key = [owner, name, singleton] #: [String, String, bool]
        seen_defs[key] += 1
        if (direct = direct_rescued_yield(defn))
          err, err_node = direct
          found << [Facts::LibraryBlock.new(owner:, name:, singleton:, error: err, helper: nil), Set[err_node.object_id]]
        elsif (fwd = forwarded_rescued_call(defn, by_name))
          err, helper, err_node = fwd
          found << [Facts::LibraryBlock.new(owner:, name:, singleton:, error: err, helper: helper), Set[err_node.object_id]]
        end
      end
    end

    # @rbs defn: Prism::DefNode
    #: (Prism::DefNode) -> [String, Prism::Node]?
    def self.direct_rescued_yield(defn)
      return nil unless defn.parameters.nil?

      begin_node = single_stmt(defn.body)
      return nil unless begin_node.is_a?(Prism::BeginNode) && begin_node.else_clause.nil? && begin_node.ensure_clause.nil?

      stmt = single_stmt(begin_node.statements)
      return nil unless stmt.is_a?(Prism::YieldNode) && stmt.arguments.nil?

      rescue_nil_error(begin_node.rescue_clause)
    end

    # @rbs defn: Prism::DefNode
    # @rbs by_name: Hash[String, Array[Prism::DefNode]]
    #: (Prism::DefNode, Hash[String, Array[Prism::DefNode]]) -> [String, String, Prism::Node]?
    def self.forwarded_rescued_call(defn, by_name)
      params = defn.parameters or return nil
      return nil unless params.requireds.empty? && params.optionals.empty? && params.rest.nil? &&
                          params.posts.empty? && params.keywords.empty? && params.keyword_rest.nil?

      blk = params.block
      return nil unless blk.is_a?(Prism::BlockParameterNode) && blk.name

      work_var = blk.name.to_s
      call = single_stmt(defn.body)
      return nil unless call.is_a?(Prism::CallNode) && (call.receiver.nil? || call.receiver.is_a?(Prism::SelfNode)) && call.block.nil?

      args = call.arguments&.arguments || []
      return nil unless args.size == 1 && local_var?(args.first, work_var)

      hname = call.name.to_s
      helpers = by_name[hname]
      return nil unless helpers && helpers.size == 1

      res = helper_rescued_error(helpers.first) or return nil
      [res[0], hname, res[1]]
    end

    # @rbs helper: Prism::DefNode
    #: (Prism::DefNode) -> [String, Prism::Node]?
    def self.helper_rescued_error(helper)
      params = helper.parameters or return nil
      return nil unless params.requireds.size == 1 && params.optionals.empty? && params.rest.nil? &&
                          params.posts.empty? && params.keywords.empty? && params.keyword_rest.nil? && params.block.nil?

      req = params.requireds.first
      return nil unless req.is_a?(Prism::RequiredParameterNode)

      work_var = req.name.to_s
      body = helper.body or return nil
      stmts = body.is_a?(Prism::StatementsNode) ? body.body : [body]
      if stmts.size == 1
        begin_node = stmts.first
        return nil unless begin_node.is_a?(Prism::BeginNode) && begin_node.else_clause.nil? && begin_node.ensure_clause.nil?
        return nil unless work_call?(single_stmt(begin_node.statements), work_var)

        return rescue_nil_error(begin_node.rescue_clause)
      end

      return nil unless stmts.size == 3

      init, begin_node, ret = stmts
      return nil unless init.is_a?(Prism::LocalVariableWriteNode) && init.value.is_a?(Prism::NilNode)

      res_var = init.name.to_s
      return nil unless begin_node.is_a?(Prism::BeginNode) && begin_node.else_clause.nil? && begin_node.ensure_clause.nil?
      return nil unless local_var?(ret, res_var)

      assign = single_stmt(begin_node.statements)
      return nil unless assign.is_a?(Prism::LocalVariableWriteNode) && assign.name.to_s == res_var && work_call?(assign.value, work_var)

      rc = begin_node.rescue_clause
      return nil unless rc.is_a?(Prism::RescueNode) && rc.subsequent.nil? && rc.exceptions.size == 1 && rc.reference.nil?

      exc = rc.exceptions.first or return nil
      err = normalized_const(exc) or return nil
      r_stmt = single_stmt(rc.statements)
      return [err, exc] if r_stmt.is_a?(Prism::LocalVariableWriteNode) && r_stmt.name.to_s == res_var && r_stmt.value.is_a?(Prism::NilNode)

      nil
    end

    # @rbs rc: Prism::RescueNode?
    #: (Prism::RescueNode?) -> [String, Prism::Node]?
    def self.rescue_nil_error(rc)
      return nil unless rc.is_a?(Prism::RescueNode) && rc.subsequent.nil? && rc.exceptions.size == 1 && rc.reference.nil?

      r_stmt = single_stmt(rc.statements)
      return nil unless r_stmt.is_a?(Prism::NilNode)

      exc = rc.exceptions.first or return nil
      err = normalized_const(exc) or return nil
      [err, exc]
    end

    # @rbs node: Prism::Node?
    # @rbs work_var: String
    #: (Prism::Node?, String) -> bool
    def self.work_call?(node, work_var)
      node.is_a?(Prism::CallNode) && node.name == :call && node.arguments.nil? && node.block.nil? && local_var?(node.receiver, work_var)
    end

    # Requires that `error` never appears in the library outside its own class
    # definition or the single accepted rescue clause.
    # @rbs roots: Array[Prism::Node]
    # @rbs error: String
    # @rbs allowed_ids: Set[Integer]
    #: (Array[Prism::Node], String, Set[Integer]) -> bool
    def self.error_isolated_in_library?(roots, error, allowed_ids)
      short = error.split("::").last.to_s
      roots.each do |root|
        pending = [root] #: Array[Prism::Node]
        while (node = pending.pop)
          case node
          when Prism::ClassNode
            next if normalized_const(node.constant_path) == short && node.body.nil?
          when Prism::ConstantWriteNode
            return false if node.name.to_s == short && !class_new_error?(node.value)
            return false if normalized_const(node.value)&.split("::")&.last == short
          when Prism::ConstantReadNode, Prism::ConstantPathNode
            return false if node.name.to_s == short && !allowed_ids.include?(node.object_id)
          when Prism::StringNode, Prism::SymbolNode
            return false if node.unescaped.include?(short)
          end
          pending.concat(node.compact_child_nodes)
        end
      end
      true
    end

    # @rbs node: Prism::Node
    #: (Prism::Node) -> bool
    def self.class_new_error?(node)
      node.is_a?(Prism::CallNode) && node.name == :new && node.block.nil? &&
        normalized_const(node.receiver) == "Class" &&
        (node.arguments&.arguments&.size == 1)
    end

    # @rbs body: Prism::Node?
    #: (Prism::Node?) -> bool
    def self.early_exit?(body)
      queue = [body].compact #: Array[Prism::Node]
      while (node = queue.shift)
        return true if node.is_a?(Prism::NextNode) || node.is_a?(Prism::BreakNode)

        queue.concat(node.compact_child_nodes) unless node.is_a?(Prism::BlockNode) || node.is_a?(Prism::LambdaNode) || node.is_a?(Prism::DefNode)
      end
      false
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

    # @rbs node: Prism::Node?
    # @rbs name: String
    #: (Prism::Node?, String) -> bool
    def self.local_var?(node, name)
      node.is_a?(Prism::LocalVariableReadNode) && node.name.to_s == name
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
