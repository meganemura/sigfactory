# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require_relative "../facts"
require_relative "../outline"
require_relative "../results"
require_relative "../trees"

module Sigfactory
  # Reads library macros defined on Module that generate forwarding instance
  # methods (`def macro(*names, to:)`), whether via `define_method` or via
  # `module_eval` of a forwarding `def`, without hardcoding macro names.
  # It is pure: library texts in, verified macro names out; and app texts
  # plus macro names in, generated Results::Delegation / Facts::Method rows out.
  module DelegationMacros
    SENDERS = %i[__send__ send public_send].freeze #: Array[Symbol]
    EVALS = %i[module_eval class_eval].freeze #: Array[Symbol]
    MACRO_OWNERS = %w[Module Class Object BasicObject Kernel Array].freeze #: Array[String]
    USED_METHODS = %w[define_method module_eval class_eval __send__ send public_send each map collect join].freeze #: Array[String]
    DYNAMIC_MUTATORS = %w[eval module_eval class_eval instance_eval class_exec module_exec instance_exec
                          send __send__ public_send refine using].to_set.freeze #: Set[String]
    ATTR_MACROS = %w[attr attr_reader attr_writer attr_accessor].to_set.freeze #: Set[String]
    DEFINERS = %i[define_method alias_method remove_method undef_method redefine_method].freeze #: Array[Symbol]

    Call = Data.define(
      :owner, #: String
      :name, #: String
      :to, #: String
      :path, #: String
      :line #: Integer
    )

    # @rbs texts: Hash[String, String] -- library source texts by path
    #: (Hash[String, String]) -> Array[String]
    def self.macros(texts)
      found = Set.new #: Set[String]
      seen_defs = Hash.new { |h, k| h[k] = 0 } #: Hash[String, Integer]
      blocked = Set.new #: Set[String]
      texts.each_value do |text|
        parsed = Trees.of(text)
        return [] unless parsed.success?

        root = parsed.value
        return [] if core_mutated?(root)

        walk_library(root, [], true, seen_defs, found, blocked)
      end
      found.select { seen_defs[_1] == 1 && !blocked.include?(_1) }.sort
    end

    # @rbs texts: Hash[String, String] -- app texts checked for calls
    # @rbs names: Array[String]
    # @rbs all_texts: Hash[String, String] -- full visible text set for tamper checks
    #: (Hash[String, String], Array[String], ?all_texts: Hash[String, String]) -> Array[Call]
    def self.calls(texts, names, all_texts: texts)
      return [] if names.empty?

      wanted = names.to_set
      return [] if all_texts.each_value.any? { |t| macro_altered?(t, wanted) }

      found = [] #: Array[Call]
      owner_unsafe = Set.new #: Set[String]
      texts.each do |path, text|
        next unless names.any? { text.include?(_1) }

        parsed = Trees.of(text)
        return [] unless parsed.success?

        collect_calls(parsed.value, [], wanted, path, found, owner_unsafe)
      end
      counts = found.map { [_1.owner, _1.name] }.tally
      found.reject { owner_unsafe.include?(_1.owner) || counts.fetch([_1.owner, _1.name], 0) != 1 }
    end

    # @rbs calls: Array[Call]
    #: (Array[Call]) -> Array[Results::Delegation]
    def self.delegations(calls)
      calls.map do |call|
        Results::Delegation.new(owner: "::#{call.owner}", name: call.name, method: call.name, to: call.to, allow_nil: false)
      end
    end

    # @rbs calls: Array[Call]
    #: (Array[Call]) -> Hash[String, Array[Facts::Method]]
    def self.methods_by_owner(calls)
      by_owner = Hash.new { |h, k| h[k] = [] } #: Hash[String, Array[Facts::Method]]
      calls.each do |call|
        by_owner[call.owner] << Facts::Method.new(
          name: call.name, singleton: false, visibility: "public", attribute_writer: false, parameters: Outline::FORWARDING
        )
      end
      by_owner
    end

    # @rbs root: Prism::Node
    #: (Prism::Node) -> bool
    def self.core_mutated?(root)
      pending = [[root, []]] #: Array[[Prism::Node, Array[String]]]
      while (pair = pending.pop)
        node, nesting = pair
        case node
        when Prism::ClassNode, Prism::ModuleNode
          seg = node.constant_path.slice
          inner = seg.start_with?("::") ? [seg.delete_prefix("::")] : [*nesting, seg]
          pending << [node.body, inner] if node.body
          next
        when Prism::DefNode
          full = nesting.join("::")
          return true if MACRO_OWNERS.include?(full) && USED_METHODS.include?(node.name.to_s)
          next if full == "Module" && node.receiver.nil? && forwarding_macro?(node)
        when Prism::CallNode
          cname = node.name.to_s
          return true if DYNAMIC_MUTATORS.include?(cname)
          return true if %i[prepend include extend].include?(node.name)
          return true if MACRO_OWNERS.include?(nesting.join("::")) && ATTR_MACROS.include?(cname)
          return true if DEFINERS.include?(node.name) || node.name == :redefine_singleton_method
        when Prism::AliasMethodNode, Prism::UndefNode
          return true
        end
        node.compact_child_nodes.each { pending << [_1, nesting] }
      end
      false
    end

    # @rbs text: String
    # @rbs wanted: Set[String]
    #: (String, Set[String]) -> bool
    def self.macro_altered?(text, wanted)
      return false unless wanted.any? { text.include?(_1) } || USED_METHODS.any? { text.include?(_1) } ||
                          DYNAMIC_MUTATORS.any? { text.include?(_1) } ||
                          text.include?("alias_method") || text.include?("undef") || text.include?("remove_method") ||
                          text.include?("attr")

      parsed = Trees.of(text)
      return true unless parsed.success?

      pending = [parsed.value] #: Array[Prism::Node]
      while (node = pending.pop)
        case node
        when Prism::DefNode
          return true if wanted.include?(node.name.to_s) || USED_METHODS.include?(node.name.to_s)
        when Prism::AliasMethodNode
          old_name = literal_name(node.old_name)
          new_name = literal_name(node.new_name)
          return true if old_name.nil? || new_name.nil? || wanted.include?(new_name) || USED_METHODS.include?(new_name)
        when Prism::UndefNode
          return true
        when Prism::CallNode
          cname = node.name.to_s
          return true if DYNAMIC_MUTATORS.include?(cname)
          if DEFINERS.include?(node.name)
            args = node.arguments&.arguments || []
            return true if args.empty? || args.any? do |a|
              n = literal_name(a)
              n.nil? || wanted.include?(n) || USED_METHODS.include?(n)
            end
          elsif ATTR_MACROS.include?(cname)
            args = node.arguments&.arguments || []
            return true if args.any? do |a|
              n = literal_name(a)
              n.nil? || wanted.include?(n) || USED_METHODS.include?(n)
            end
          end
        end
        pending.concat(node.compact_child_nodes)
      end
      false
    end

    # @rbs node: Prism::Node
    # @rbs nesting: Array[String]
    # @rbs direct: bool
    # @rbs seen_defs: Hash[String, Integer]
    # @rbs found: Set[String]
    # @rbs blocked: Set[String]
    #: (Prism::Node, Array[String], bool, Hash[String, Integer], Set[String], Set[String]) -> void
    def self.walk_library(node, nesting, direct, seen_defs, found, blocked)
      case node
      when Prism::ClassNode, Prism::ModuleNode
        seg = node.constant_path.slice
        inner = seg.start_with?("::") ? [seg.delete_prefix("::")] : [*nesting, seg]
        walk_library(node.body, inner, direct, seen_defs, found, blocked) if node.body
      when Prism::StatementsNode
        node.body.each { walk_library(_1, nesting, direct, seen_defs, found, blocked) }
      when Prism::ProgramNode
        walk_library(node.statements, nesting, direct, seen_defs, found, blocked)
      when Prism::DefNode
        name = node.name.to_s
        if node.receiver.nil? && nesting.join("::") == "Module"
          seen_defs[name] += 1
          if direct && forwarding_macro?(node)
            found << name
          else
            blocked << name
          end
        else
          blocked << name if !direct && nesting.join("::") == "Module"
        end
      else
        node.compact_child_nodes.each { walk_library(_1, nesting, false, seen_defs, found, blocked) }
      end
    end

    # @rbs defn: Prism::DefNode
    #: (Prism::DefNode) -> bool
    def self.forwarding_macro?(defn)
      params = defn.parameters or return false
      return false unless params.requireds.empty? && params.optionals.empty? && params.posts.empty? &&
                          params.keyword_rest.nil? && params.block.nil?
      return false unless params.rest.is_a?(Prism::RestParameterNode) && params.rest.name
      return false unless params.keywords.size == 1

      kw = params.keywords.first
      return false unless kw.is_a?(Prism::RequiredKeywordParameterNode)

      names_var = params.rest.name.to_s
      to_var = kw.name.to_s.delete_suffix(":")
      body = defn.body or return false
      stmts = body.is_a?(Prism::StatementsNode) ? body.body : [body]
      define_method_forwarder?(stmts, names_var, to_var) || eval_forwarder?(stmts, names_var, to_var)
    end

    # @rbs stmts: Array[Prism::Node]
    # @rbs names_var: String
    # @rbs to_var: String
    #: (Array[Prism::Node], String, String) -> bool
    def self.define_method_forwarder?(stmts, names_var, to_var)
      return false unless stmts.size == 1

      each_call = stmts.first
      return false unless each_call.is_a?(Prism::CallNode) && each_call.name == :each &&
                          each_call.arguments.nil? && local_var?(each_call.receiver, names_var)

      outer = each_call.block
      return false unless outer.is_a?(Prism::BlockNode)

      n_var = single_block_param(outer) or return false
      outer_body = single_stmt(outer.body) or return false
      return false unless outer_body.is_a?(Prism::CallNode) && outer_body.name == :define_method
      return false unless outer_body.receiver.nil? || outer_body.receiver.is_a?(Prism::SelfNode)

      dm_args = outer_body.arguments&.arguments || []
      return false unless dm_args.size == 1 && local_var?(dm_args.first, n_var)

      inner = outer_body.block
      return false unless inner.is_a?(Prism::BlockNode)

      fwd = forwarding_block_params(inner) or return false
      rest_var, kw_var, blk_var = fwd
      vars = [to_var, n_var, rest_var, kw_var, blk_var].compact
      return false unless vars.uniq.size == vars.size && names_var != n_var

      inner_body = single_stmt(inner.body) or return false
      return false unless inner_body.is_a?(Prism::CallNode) && SENDERS.include?(inner_body.name)
      return false unless target_receiver?(inner_body.receiver, to_var)

      call_args = inner_body.arguments&.arguments || []
      return false unless local_var?(call_args[0], n_var)

      splat = call_args[1]
      return false unless splat.is_a?(Prism::SplatNode) && local_var?(splat.expression, rest_var)

      if kw_var
        return false unless call_args.size == 3

        kws = call_args[2]
        return false unless kws.is_a?(Prism::KeywordHashNode) && kws.elements.size == 1 &&
                            kws.elements.first.is_a?(Prism::AssocSplatNode) &&
                            local_var?(kws.elements.first.value, kw_var)
      else
        return false unless call_args.size == 2
      end

      blk = inner_body.block
      blk.is_a?(Prism::BlockArgumentNode) && local_var?(blk.expression, blk_var)
    end

    # @rbs stmts: Array[Prism::Node]
    # @rbs names_var: String
    # @rbs to_var: String
    #: (Array[Prism::Node], String, String) -> bool
    def self.eval_forwarder?(stmts, names_var, to_var)
      return true if each_eval_forwarder?(stmts, names_var, to_var)

      code_var = nil #: String?
      case stmts.size
      when 2
        assign = stmts[0]
        return false unless assign.is_a?(Prism::LocalVariableWriteNode)
        return false unless map_def_lines?(assign.value, names_var, to_var)

        code_var = assign.name.to_s
        eval_call = stmts[1]
      when 1
        eval_call = stmts[0]
      else
        return false
      end
      return false unless eval_call.is_a?(Prism::CallNode) && EVALS.include?(eval_call.name) && eval_call.block.nil?
      return false unless eval_call.receiver.nil? || eval_call.receiver.is_a?(Prism::SelfNode)

      args = eval_call.arguments&.arguments || []
      return false unless args.size == 1

      joined = args.first
      return false unless joined.is_a?(Prism::CallNode) && joined.name == :join && joined.block.nil?

      j_args = joined.arguments&.arguments || []
      return false unless j_args.size == 1

      first = j_args.first
      return false unless first.is_a?(Prism::StringNode) && ["\n", ";"].include?(first.unescaped)

      if code_var
        local_var?(joined.receiver, code_var)
      else
        map_def_lines?(joined.receiver, names_var, to_var)
      end
    end

    # @rbs stmts: Array[Prism::Node]
    # @rbs names_var: String
    # @rbs to_var: String
    #: (Array[Prism::Node], String, String) -> bool
    def self.each_eval_forwarder?(stmts, names_var, to_var)
      return false unless stmts.size == 1

      each_call = stmts.first
      return false unless each_call.is_a?(Prism::CallNode) && each_call.name == :each &&
                          each_call.arguments.nil? && local_var?(each_call.receiver, names_var)

      blk = each_call.block
      return false unless blk.is_a?(Prism::BlockNode)

      n_var = single_block_param(blk) or return false
      return false unless n_var != to_var && n_var != names_var

      eval_call = single_stmt(blk.body)
      return false unless eval_call.is_a?(Prism::CallNode) && EVALS.include?(eval_call.name) && eval_call.block.nil?
      return false unless eval_call.receiver.nil? || eval_call.receiver.is_a?(Prism::SelfNode)

      args = eval_call.arguments&.arguments || []
      args.size == 1 && forwarding_def_string?(args.first, n_var, to_var)
    end

    # @rbs node: Prism::Node?
    # @rbs names_var: String
    # @rbs to_var: String
    #: (Prism::Node?, String, String) -> bool
    def self.map_def_lines?(node, names_var, to_var)
      return false unless node.is_a?(Prism::CallNode) && %i[map collect].include?(node.name) &&
                          node.arguments.nil? && local_var?(node.receiver, names_var)

      blk = node.block
      return false unless blk.is_a?(Prism::BlockNode)

      n_var = single_block_param(blk) or return false
      return false unless n_var != to_var && n_var != names_var

      forwarding_def_string?(single_stmt(blk.body), n_var, to_var)
    end

    # @rbs body: Prism::Node?
    # @rbs n_var: String
    # @rbs to_var: String
    #: (Prism::Node?, String, String) -> bool
    def self.forwarding_def_string?(body, n_var, to_var)
      return false unless body.is_a?(Prism::InterpolatedStringNode)

      parts = body.parts.map do |part|
        case part
        when Prism::StringNode then part.unescaped
        when Prism::EmbeddedStatementsNode
          inner = single_stmt(part.statements)
          if local_var?(inner, n_var) then "${NAME}"
          elsif local_var?(inner, to_var) then "${TO}"
          else return false
          end
        else
          return false
        end
      end.join
      parts.match?(/\Adef \$\{NAME\}\(\.\.\.\) = \$\{TO\}\.\$\{NAME\}\(\.\.\.\)\z/) ||
        parts.match?(/\Adef \$\{NAME\}\(\.\.\.\);\s*\$\{TO\}\.\$\{NAME\}\(\.\.\.\);\s*end\z/)
    end

    # @rbs node: Prism::Node?
    # @rbs to_var: String
    #: (Prism::Node?, String) -> bool
    def self.target_receiver?(node, to_var)
      return true if local_var?(node, to_var)
      return false unless node.is_a?(Prism::CallNode) && SENDERS.include?(node.name) && node.block.nil?
      return false unless node.receiver.nil? || node.receiver.is_a?(Prism::SelfNode)

      args = node.arguments&.arguments || []
      args.size == 1 && local_var?(args.first, to_var)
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

    # @rbs block: Prism::BlockNode
    #: (Prism::BlockNode) -> String?
    def self.single_block_param(block)
      params = block.parameters
      return nil unless params.is_a?(Prism::BlockParametersNode) && params.parameters

      p = params.parameters
      return nil unless p.requireds.size == 1 && p.optionals.empty? && p.rest.nil? &&
                        p.posts.empty? && p.keywords.empty? && p.keyword_rest.nil? && p.block.nil?

      req = p.requireds.first
      req.is_a?(Prism::RequiredParameterNode) ? req.name.to_s : nil
    end

    # @rbs block: Prism::BlockNode
    #: (Prism::BlockNode) -> [String, String?, String]?
    def self.forwarding_block_params(block)
      params = block.parameters
      return nil unless params.is_a?(Prism::BlockParametersNode) && params.parameters

      p = params.parameters
      return nil unless p.requireds.empty? && p.optionals.empty? && p.posts.empty? && p.keywords.empty?
      return nil unless p.rest.is_a?(Prism::RestParameterNode) && p.rest.name
      return nil unless p.block.is_a?(Prism::BlockParameterNode) && p.block.name

      kw_name =
        if p.keyword_rest.nil?
          nil
        elsif p.keyword_rest.is_a?(Prism::KeywordRestParameterNode) && p.keyword_rest.name
          p.keyword_rest.name.to_s
        else
          return nil
        end

      [p.rest.name.to_s, kw_name, p.block.name.to_s]
    end

    # @rbs node: Prism::Node
    # @rbs nesting: Array[String]
    # @rbs wanted: Set[String]
    # @rbs path: String
    # @rbs found: Array[Call]
    # @rbs owner_unsafe: Set[String]
    #: (Prism::Node, Array[String], Set[String], String, Array[Call], Set[String]) -> void
    def self.collect_calls(node, nesting, wanted, path, found, owner_unsafe)
      case node
      when Prism::ProgramNode
        collect_calls(node.statements, nesting, wanted, path, found, owner_unsafe)
      when Prism::StatementsNode
        node.body.each { collect_calls(_1, nesting, wanted, path, found, owner_unsafe) }
      when Prism::ClassNode, Prism::ModuleNode
        seg = node.constant_path.slice
        inner = seg.start_with?("::") ? [seg.delete_prefix("::")] : [*nesting, seg]
        collect_calls(node.body, inner, wanted, path, found, owner_unsafe) if node.body
      when Prism::DefNode, Prism::SingletonClassNode, Prism::BlockNode, Prism::LambdaNode
        nil
      when Prism::AliasMethodNode
        owner_unsafe << nesting.join("::") unless nesting.empty?
      when Prism::CallNode
        owner = nesting.join("::")
        if !nesting.empty? && (DEFINERS.include?(node.name) || %i[include prepend extend].include?(node.name))
          owner_unsafe << owner unless wanted.include?(node.name.to_s)
        end
        return if nesting.empty? || !node.receiver.nil? || !node.block.nil? || node.call_operator == "&."
        return unless wanted.include?(node.name.to_s)

        args = node.arguments&.arguments || []
        return if args.size < 2

        options = args.last
        return unless options.is_a?(Prism::KeywordHashNode) && options.elements.size == 1

        pair = options.elements.first
        return unless pair.is_a?(Prism::AssocNode) && literal_name(pair.key) == "to"

        to = literal_name(pair.value)
        return unless to && to.match?(/\A@?[a-z_]\w*[?!]?\z/)

        names = args[0...-1].to_a.filter_map { literal_name(_1) }
        return unless names.size == args.size - 1 && names.all? { _1.match?(/\A[a-z_]\w*[?!]?\z/) }

        line = node.location.start_line
        names.each { found << Call.new(owner:, name: _1, to:, path:, line:) }
      end
    end

    # @rbs node: Prism::Node?
    #: (Prism::Node?) -> String?
    def self.literal_name(node)
      case node
      when Prism::SymbolNode, Prism::StringNode then node.unescaped
      end
    end
  end
end
