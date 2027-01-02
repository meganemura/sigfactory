# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require_relative "../facts"
require_relative "../trees"

module Sigfactory
  # Detects library record-finder methods that return one instance for a single
  # non-Array argument (e.g. `Row.get`), paired with library desk/controller
  # classes that parse `:key` segments from a route pattern and merge them over
  # query params before instantiating and calling the action.
  module RouteFinders
    MUTATORS = %w[eval module_eval class_eval instance_eval class_exec module_exec instance_exec
                  send __send__ public_send define_method define_singleton_method alias_method
                  remove_method undef_method redefine_method include prepend extend
                  instance_variable_get instance_variable_set class_variable_get class_variable_set
                  const_get const_set remove_const refine using].to_set.freeze #: Set[String]
    CORE_OWNERS = %w[Array Hash String Regexp Integer Object Module Class Kernel BasicObject].to_set.freeze #: Set[String]

    Resolved = Data.define(
      :path, #: String
      :line, #: Integer
      :owner, #: String
      :name, #: String
      :result_type #: String
    )

    # @rbs texts: Hash[String, String] -- library source texts by path
    #: (Hash[String, String]) -> Array[Facts::LibraryRoute]
    def self.routes(texts)
      finders = [] #: Array[[String, String]]
      desks = [] #: Array[[String, String, String, String]]
      class_counts = Hash.new { |h, k| h[k] = 0 } #: Hash[String, Integer]
      blocked = Set.new #: Set[String]
      texts.each_value do |text|
        parsed = Trees.of(text)
        return [] unless parsed.success?

        root = parsed.value
        return [] if unsafe_library?(root)

        collect_library(root, [], true, finders, desks, class_counts, blocked)
      end

      return [] unless finders.size == 1 && desks.size == 1

      f_owner, f_name = finders.first
      d_owner, p_name, params_name, action_name = desks.first
      return [] if blocked.include?(f_owner) || blocked.include?(d_owner)
      return [] if class_counts[f_owner] != 1 || class_counts[d_owner] != 1

      [Facts::LibraryRoute.new(
        finder_owner: f_owner, finder_name: f_name, desk_owner: d_owner,
        path_method: p_name, params_reader: params_name, action_name: action_name
      )]
    end

    # Resolves `<Model>.<finder>(<params>[:key])` defs on direct subclasses of
    # `desk_owner` when `:key` is a required path segment on that subclass and
    # no code tampers with params, models, core classes, or calls outside visit.
    # @rbs texts: Hash[String, String]
    # @rbs routes: Array[Facts::LibraryRoute]
    #: (Hash[String, String], Array[Facts::LibraryRoute]) -> Array[Resolved]
    def self.resolved(texts, routes)
      return [] if routes.empty?

      results = [] #: Array[Resolved]
      all_parsed = {} #: Hash[String, Prism::Node]
      texts.each do |path, text|
        next unless path.end_with?(".rb")

        parsed = Trees.of(text)
        return [] unless parsed.success?

        all_parsed[path] = parsed.value
      end

      routes.each do |rt|
        models = direct_subclasses(all_parsed, rt.finder_owner)
        desk_entries, desk_counts = direct_subclass_nodes(all_parsed, rt.desk_owner)
        desk_names = desk_entries.map { _1[1] }.to_set
        return [] if app_unsafe?(all_parsed, rt, models, desk_names)

        desk_entries.each do |path, owner, body|
          next if desk_counts[owner] != 1

          segs = required_segments(body, rt.path_method)
          next unless segs

          action_defs = direct_instance_defs(body)
          next unless action_defs.size == 1

          defn = action_defs.first
          next unless defn.name.to_s == rt.action_name

          model = match_find_call(defn, owner, models, segs, rt.finder_name, rt.params_reader)
          next unless model

          results << Resolved.new(path:, line: defn.location.start_line, owner: "::#{owner}", name: defn.name.to_s, result_type: "::#{model}")
        end
      end
      results
    end

    # @rbs root: Prism::Node
    #: (Prism::Node) -> bool
    def self.unsafe_library?(root)
      pending = [[root, []]] #: Array[[Prism::Node, Array[String]]]
      while (pair = pending.pop)
        node, nesting = pair
        case node
        when Prism::ClassNode, Prism::ModuleNode
          seg = normalized_const(node.constant_path)
          return true if seg.nil?

          inner = root_const?(node.constant_path) ? seg.split("::") : [*nesting, *seg.split("::")]
          return true if CORE_OWNERS.include?(inner.join("::"))

          pending << [node.body, inner] if node.body
          next
        when Prism::SingletonClassNode
          return true unless node.expression.is_a?(Prism::SelfNode)
        when Prism::DefNode
          return true if !node.receiver.nil? && !node.receiver.is_a?(Prism::SelfNode)
        when Prism::CallNode
          return true if MUTATORS.include?(node.name.to_s)
        when Prism::AliasMethodNode, Prism::UndefNode
          return true
        end
        node.compact_child_nodes.each { pending << [_1, nesting] }
      end
      false
    end

    # @rbs node: Prism::Node
    # @rbs nesting: Array[String]
    # @rbs direct: bool
    # @rbs finders: Array[[String, String]]
    # @rbs desks: Array[[String, String, String, String]]
    # @rbs class_counts: Hash[String, Integer]
    # @rbs blocked: Set[String]
    #: (Prism::Node, Array[String], bool, Array[[String, String]], Array[[String, String, String, String]], Hash[String, Integer], Set[String]) -> void
    def self.collect_library(node, nesting, direct, finders, desks, class_counts, blocked)
      case node
      when Prism::ProgramNode
        collect_library(node.statements, nesting, direct, finders, desks, class_counts, blocked)
      when Prism::StatementsNode
        node.body.each { collect_library(_1, nesting, direct, finders, desks, class_counts, blocked) }
      when Prism::ClassNode
        seg = normalized_const(node.constant_path) or return
        inner = root_const?(node.constant_path) ? seg.split("::") : [*nesting, *seg.split("::")]
        owner = inner.join("::")
        class_counts[owner] += 1
        plain_super = node.superclass.nil? || normalized_const(node.superclass) == "Object"
        if !direct || !plain_super
          blocked << owner
        elsif node.body
          class_defs, inst_defs, attr_readers, has_writer, clean = class_members(node.body)
          blocked << owner unless clean
          if (fname = finder_method(class_defs))
            finders << [owner, fname]
          end
          if (desk_info = desk_methods(class_defs, inst_defs, attr_readers, has_writer))
            desks << [owner, desk_info[0], desk_info[1], desk_info[2]]
          end
        end
        collect_library(node.body, inner, direct, finders, desks, class_counts, blocked) if node.body
      when Prism::ModuleNode
        seg = normalized_const(node.constant_path) or return
        inner = root_const?(node.constant_path) ? seg.split("::") : [*nesting, *seg.split("::")]
        collect_library(node.body, inner, direct, finders, desks, class_counts, blocked) if node.body
      else
        node.compact_child_nodes.each { collect_library(_1, nesting, false, finders, desks, class_counts, blocked) }
      end
    end

    # @rbs body: Prism::Node
    #: (Prism::Node) -> [Array[Prism::DefNode], Array[Prism::DefNode], Array[String], bool, bool]
    def self.class_members(body)
      class_defs = [] #: Array[Prism::DefNode]
      inst_defs = [] #: Array[Prism::DefNode]
      attr_readers = [] #: Array[String]
      has_writer = false
      clean = true
      stmts = body.is_a?(Prism::StatementsNode) ? body.body : [body]
      stmts.each do |stmt|
        case stmt
        when Prism::DefNode
          if stmt.receiver.is_a?(Prism::SelfNode)
            class_defs << stmt
          elsif stmt.receiver.nil?
            inst_defs << stmt
          else
            clean = false
          end
        when Prism::SingletonClassNode
          unless stmt.expression.is_a?(Prism::SelfNode) && stmt.body
            clean = false
            next
          end

          sstmts = stmt.body.is_a?(Prism::StatementsNode) ? stmt.body.body : [stmt.body]
          sstmts.each do |s|
            if s.is_a?(Prism::DefNode) && s.receiver.nil?
              class_defs << s
            elsif s.is_a?(Prism::CallNode) && %i[attr_accessor attr_writer private].include?(s.name)
              next
            else
              clean = false
            end
          end
        when Prism::CallNode
          if stmt.name == :attr_reader
            (stmt.arguments&.arguments || []).each do |arg|
              attr_readers << arg.unescaped if arg.is_a?(Prism::SymbolNode)
            end
          elsif %i[attr_accessor attr_writer].include?(stmt.name)
            has_writer = true
          elsif stmt.name != :private
            clean = false
          end
        else
          clean = false
        end
      end
      [class_defs, inst_defs, attr_readers, has_writer, clean]
    end

    # Strictly matches either:
    # - LIB1: `def self.get(*numbers); return rows.values_at(...) if numbers.size > 1 || numbers.first.is_a?(Array); rows.fetch(numbers.first.to_i); end`
    # - LIB2: `def get(number, *others); many = number.is_a?(Array) || others.any?; many ? ... : row(number); end` with `def row(number) = rows.fetch(Integer(number))`
    # @rbs class_defs: Array[Prism::DefNode]
    #: (Array[Prism::DefNode]) -> String?
    def self.finder_method(class_defs)
      names = class_defs.map { _1.name.to_s }.tally
      return nil if names.any? { |_, c| c > 1 }

      class_defs.each do |defn|
        params = defn.parameters or next
        body = defn.body or next
        stmts = body.is_a?(Prism::StatementsNode) ? body.body : [body]
        if params.requireds.empty? && params.optionals.empty? && params.posts.empty? &&
           params.rest.is_a?(Prism::RestParameterNode) && params.rest.name &&
           params.keywords.empty? && params.keyword_rest.nil? && params.block.nil? &&
           stmts.size == 2
          rname = params.rest.name.to_s
          ret_node, last_node = stmts
          next unless ret_node.is_a?(Prism::IfNode) && ret_node.subsequent.nil?
          next unless ret_node.statements && single_stmt(ret_node.statements).is_a?(Prism::ReturnNode)
          next unless rest_many_guard?(ret_node.predicate, rname)
          next unless last_node && rows_fetch_first?(last_node, rname)

          return defn.name.to_s
        elsif params.requireds.size == 1 && params.optionals.empty? && params.posts.empty? &&
              params.rest.is_a?(Prism::RestParameterNode) && params.rest.name &&
              params.keywords.empty? && params.keyword_rest.nil? && params.block.nil? &&
              stmts.size == 2
          req = params.requireds.first
          next unless req.is_a?(Prism::RequiredParameterNode)

          nvar = req.name.to_s
          rest_var = params.rest.name.to_s
          assign, cond = stmts
          next unless assign.is_a?(Prism::LocalVariableWriteNode) && assign.value.is_a?(Prism::OrNode)
          next unless array_check?(assign.value.left, nvar) && any_check?(assign.value.right, rest_var)
          next unless cond.is_a?(Prism::IfNode) && local_var?(cond.predicate, assign.name.to_s) && cond.subsequent.is_a?(Prism::ElseNode)

          else_stmt = single_stmt(cond.subsequent.statements)
          next unless else_stmt.is_a?(Prism::CallNode) && else_stmt.receiver.nil?

          e_args = else_stmt.arguments&.arguments || []
          next unless e_args.size == 1 && local_var?(e_args.first, nvar)

          helper = class_defs.find { _1.name == else_stmt.name }
          return defn.name.to_s if helper && helper_rows_fetch?(helper)
        end
      end
      nil
    end

    # @rbs node: Prism::Node
    # @rbs rname: String
    #: (Prism::Node, String) -> bool
    def self.rest_many_guard?(node, rname)
      return false unless node.is_a?(Prism::OrNode)

      l = node.left
      r = node.right
      return false unless l.is_a?(Prism::CallNode) && l.name == :> &&
                          l.receiver.is_a?(Prism::CallNode) && l.receiver.name == :size && local_var?(l.receiver.receiver, rname)

      l_args = l.arguments&.arguments || []
      l_first = l_args.first
      size_gt_1 = l_args.size == 1 && l_first.is_a?(Prism::IntegerNode) && l_first.value == 1

      return false unless r.is_a?(Prism::CallNode) && r.name == :is_a? &&
                          r.receiver.is_a?(Prism::CallNode) && r.receiver.name == :first && local_var?(r.receiver.receiver, rname)

      r_args = r.arguments&.arguments || []
      first_arr = r_args.size == 1 && normalized_const(r_args.first) == "Array"
      size_gt_1 && first_arr
    end

    # @rbs node: Prism::Node
    # @rbs rname: String
    #: (Prism::Node, String) -> bool
    def self.rows_fetch_first?(node, rname)
      return false unless node.is_a?(Prism::CallNode) && node.name == :fetch && node.block.nil?
      return false unless node.receiver.is_a?(Prism::CallNode) && node.receiver.receiver.nil? && node.receiver.name == :rows

      args = node.arguments&.arguments || []
      return false unless args.size == 1

      idx = args.first
      idx.is_a?(Prism::CallNode) && idx.name == :to_i && idx.arguments.nil? &&
        idx.receiver.is_a?(Prism::CallNode) && idx.receiver.name == :first && local_var?(idx.receiver.receiver, rname)
    end

    # @rbs node: Prism::Node
    # @rbs var: String
    #: (Prism::Node, String) -> bool
    def self.array_check?(node, var)
      return false unless node.is_a?(Prism::CallNode) && node.name == :is_a? && local_var?(node.receiver, var)

      args = node.arguments&.arguments || []
      args.size == 1 && normalized_const(args.first) == "Array"
    end

    # @rbs node: Prism::Node
    # @rbs var: String
    #: (Prism::Node, String) -> bool
    def self.any_check?(node, var)
      node.is_a?(Prism::CallNode) && node.name == :any? && node.arguments.nil? && node.block.nil? && local_var?(node.receiver, var)
    end

    # @rbs node: Prism::Node?
    # @rbs name: String
    #: (Prism::Node?, String) -> bool
    def self.local_var?(node, name)
      node.is_a?(Prism::LocalVariableReadNode) && node.name.to_s == name
    end

    # @rbs helper: Prism::DefNode
    #: (Prism::DefNode) -> bool
    def self.helper_rows_fetch?(helper)
      params = helper.parameters or return false
      return false unless params.requireds.size == 1 && params.rest.nil? && params.keywords.empty? && params.block.nil?

      req = params.requireds.first
      return false unless req.is_a?(Prism::RequiredParameterNode)

      nvar = req.name.to_s
      stmt = single_stmt(helper.body)
      return false unless stmt.is_a?(Prism::CallNode) && stmt.name == :fetch && stmt.block.nil?
      return false unless stmt.receiver.is_a?(Prism::CallNode) && stmt.receiver.receiver.nil? && stmt.receiver.name == :rows

      args = stmt.arguments&.arguments || []
      return false unless args.size == 1

      conv = args.first
      return false unless conv.is_a?(Prism::CallNode) && conv.name == :Integer && conv.receiver.nil?

      c_args = conv.arguments&.arguments || []
      c_args.size == 1 && local_var?(c_args.first, nvar)
    end

    # Strictly recognizes a desk class where `path` stores the route string,
    # `visit(text, **query)` merges parsed `:key` segments OVER `query` and
    # returns `new(params).<action>`, and `<params>` is a read-only reader.
    # @rbs class_defs: Array[Prism::DefNode]
    # @rbs inst_defs: Array[Prism::DefNode]
    # @rbs attr_readers: Array[String]
    # @rbs has_writer: bool
    #: (Array[Prism::DefNode], Array[Prism::DefNode], Array[String], bool) -> [String, String, String]?
    def self.desk_methods(class_defs, inst_defs, attr_readers, has_writer)
      return nil if has_writer

      c_names = class_defs.map { _1.name.to_s }.tally
      i_names = inst_defs.map { _1.name.to_s }.tally
      return nil if c_names.any? { |_, c| c > 1 } || i_names.any? { |_, c| c > 1 }

      path_def = class_defs.find do |d|
        p = d.parameters
        p && p.requireds.size == 1 && p.optionals.empty? && p.rest.nil? && p.keywords.empty? && p.keyword_rest.nil? && p.block.nil? &&
          (d.body&.slice.to_s.include?("@") || d.body&.slice.to_s.include?("pattern"))
      end or return nil

      visit_def = class_defs.find do |d|
        p = d.parameters
        next false unless p && p.requireds.size == 1 && p.optionals.empty? && p.rest.nil? &&
                          p.keywords.empty? && p.keyword_rest.is_a?(Prism::KeywordRestParameterNode) && p.block.nil?

        stmts = d.body.is_a?(Prism::StatementsNode) ? d.body.body : [d.body].compact
        last = stmts.last
        next false unless last.is_a?(Prism::CallNode) && last.block.nil? &&
                          last.receiver.is_a?(Prism::CallNode) && last.receiver.receiver.nil? && last.receiver.name == :new

        src = d.body&.slice.to_s
        qname = p.keyword_rest.name.to_s
        (src.include?("#{qname}.merge(") && !src.include?(".merge(#{qname})")) ||
          (src.include?("named_captures.each") && src.include?("params[name.to_sym] = value"))
      end or return nil

      last_call = (visit_def.body.is_a?(Prism::StatementsNode) ? visit_def.body.body.last : visit_def.body)
      return nil unless last_call.is_a?(Prism::CallNode)

      action_name = last_call.name.to_s

      init_def = inst_defs.find { _1.name == :initialize } or return nil
      return nil unless init_def.parameters&.requireds&.size == 1

      reader =
        if attr_readers.size == 1 && inst_defs.none? { _1.name.to_s == attr_readers.first }
          attr_readers.first
        else
          r = inst_defs.find { _1.name != :initialize && _1.name.to_s != action_name && _1.parameters.nil? }
          return nil unless r && single_stmt(r.body).is_a?(Prism::InstanceVariableReadNode)

          r.name.to_s
        end
      return nil unless reader

      [path_def.name.to_s, reader, action_name]
    end

    # @rbs all_parsed: Hash[String, Prism::Node]
    # @rbs rt: Facts::LibraryRoute
    # @rbs models: Set[String]
    # @rbs desk_names: Set[String]
    #: (Hash[String, Prism::Node], Facts::LibraryRoute, Set[String], Set[String]) -> bool
    def self.app_unsafe?(all_parsed, rt, models, desk_names)
      forbidden_defs = [rt.finder_name, rt.path_method, rt.params_reader, "rows", "row", "visit", "initialize"].to_set
      params_ivar = "@#{rt.params_reader}"
      all_parsed.each_value do |root|
        pending = [[root, []]] #: Array[[Prism::Node, Array[String]]]
        while (pair = pending.pop)
          node, nesting = pair
          case node
          when Prism::ClassNode, Prism::ModuleNode
            seg = normalized_const(node.constant_path)
            return true if seg.nil?

            inner = root_const?(node.constant_path) ? seg.split("::") : [*nesting, *seg.split("::")]
            full = inner.join("::")
            return true if CORE_OWNERS.include?(full) || full == rt.finder_owner || full == rt.desk_owner
            if node.is_a?(Prism::ClassNode) && node.superclass
              sup = resolve_const(node.superclass, nesting, Set.new)
              return true if sup && desk_names.include?(sup)
            end

            pending << [node.body, inner] if node.body
            next
          when Prism::SingletonClassNode
            return true
          when Prism::DefNode
            return true if forbidden_defs.include?(node.name.to_s)
            return true if !node.receiver.nil? && !node.receiver.is_a?(Prism::SelfNode)
          when Prism::AliasMethodNode, Prism::UndefNode
            return true
          when Prism::InstanceVariableReadNode, Prism::InstanceVariableWriteNode,
               Prism::InstanceVariableOrWriteNode, Prism::InstanceVariableAndWriteNode,
               Prism::InstanceVariableOperatorWriteNode
            return true if node.name.to_s == params_ivar
          when Prism::CallNode
            cname = node.name.to_s
            return true if MUTATORS.include?(cname)
            return true if cname == rt.path_method && (!node.receiver.nil? || !nesting_matches_desk?(nesting, desk_names))
            return true if %i[attr_writer attr_accessor].include?(node.name) &&
                           (node.arguments&.arguments || []).any? { _1.is_a?(Prism::SymbolNode) && _1.unescaped == rt.params_reader }
            return true if node.name == :new && node.receiver && (desk_names.include?(resolve_const(node.receiver, nesting, Set.new).to_s) || normalized_const(node.receiver) == rt.desk_owner)
            return true if cname == "rows"
            return true if cname == rt.params_reader && !node.arguments.nil?
          end
          node.compact_child_nodes.each { pending << [_1, nesting] }
        end
      end
      false
    end

    # @rbs nesting: Array[String]
    # @rbs desk_names: Set[String]
    #: (Array[String], Set[String]) -> bool
    def self.nesting_matches_desk?(nesting, desk_names) = desk_names.include?(nesting.join("::"))

    # @rbs all_parsed: Hash[String, Prism::Node]
    # @rbs base: String
    #: (Hash[String, Prism::Node], String) -> Set[String]
    def self.direct_subclasses(all_parsed, base)
      found = Set.new #: Set[String]
      all_parsed.each_value do |root|
        walk_direct_classes(root, []) do |_, owner, sup, _|
          found << owner if sup == base
        end
      end
      found
    end

    # @rbs all_parsed: Hash[String, Prism::Node]
    # @rbs base: String
    #: (Hash[String, Prism::Node], String) -> [Array[[String, String, Prism::Node]], Hash[String, Integer]]
    def self.direct_subclass_nodes(all_parsed, base)
      found = [] #: Array[[String, String, Prism::Node]]
      counts = Hash.new { |h, k| h[k] = 0 } #: Hash[String, Integer]
      all_parsed.each do |path, root|
        walk_direct_classes(root, []) do |_, owner, sup, body|
          next unless sup == base

          counts[owner] += 1
          found << [path, owner, body] if body
        end
      end
      [found, counts]
    end

    # @rbs node: Prism::Node
    # @rbs nesting: Array[String]
    #: (Prism::Node, Array[String]) { (Prism::ClassNode, String, String?, Prism::Node?) -> void } -> void
    def self.walk_direct_classes(node, nesting, &block)
      case node
      when Prism::ProgramNode
        walk_direct_classes(node.statements, nesting, &block)
      when Prism::StatementsNode
        node.body.each { walk_direct_classes(_1, nesting, &block) }
      when Prism::ClassNode
        seg = normalized_const(node.constant_path) or return
        inner = root_const?(node.constant_path) ? seg.split("::") : [*nesting, *seg.split("::")]
        owner = inner.join("::")
        sup = node.superclass ? resolve_const(node.superclass, nesting, Set.new) : nil
        block.call(node, owner, sup, node.body)
        walk_direct_classes(node.body, inner, &block) if node.body
      when Prism::ModuleNode
        seg = normalized_const(node.constant_path) or return
        inner = root_const?(node.constant_path) ? seg.split("::") : [*nesting, *seg.split("::")]
        walk_direct_classes(node.body, inner, &block) if node.body
      end
    end

    # Extracts required `:key` segments from a single literal `path "/..."` call.
    # Rejects regex metacharacters so patterns like `/eggs|other/:id` stay open.
    # @rbs body: Prism::Node
    # @rbs path_method: String
    #: (Prism::Node, String) -> Set[String]?
    def self.required_segments(body, path_method)
      stmts = body.is_a?(Prism::StatementsNode) ? body.body : [body]
      calls = stmts.select { _1.is_a?(Prism::CallNode) && _1.receiver.nil? && _1.name.to_s == path_method }
      return nil unless calls.size == 1

      # Reject nested/conditional path calls inside the class body.
      nested_count = 0
      pending = [body] #: Array[Prism::Node]
      while (node = pending.pop)
        nested_count += 1 if node.is_a?(Prism::CallNode) && node.name.to_s == path_method
        pending.concat(node.compact_child_nodes)
      end
      return nil unless nested_count == 1

      call = calls.first
      return nil unless call.is_a?(Prism::CallNode) && call.block.nil?

      args = call.arguments&.arguments || []
      return nil unless args.size == 1 && args.first.is_a?(Prism::StringNode)

      str = args.first
      return nil unless str.is_a?(Prism::StringNode)

      raw = str.unescaped
      return nil if raw.match?(/[|?*+()\[\]{}\\^$.]/)

      raw.split("/").filter_map { _1.delete_prefix(":") if _1.match?(/\A:[a-z_]\w*\z/) }.to_set
    end

    # @rbs body: Prism::Node
    #: (Prism::Node) -> Array[Prism::DefNode]
    def self.direct_instance_defs(body)
      stmts = body.is_a?(Prism::StatementsNode) ? body.body : [body]
      stmts.filter_map { _1 if _1.is_a?(Prism::DefNode) && _1.receiver.nil? }
    end

    # Matches `Model.get(params[:id])` where `:id` is in `segs`.
    # @rbs defn: Prism::DefNode
    # @rbs owner: String
    # @rbs models: Set[String]
    # @rbs segs: Set[String]
    # @rbs finder_name: String
    # @rbs params_reader: String
    #: (Prism::DefNode, String, Set[String], Set[String], String, String) -> String?
    def self.match_find_call(defn, owner, models, segs, finder_name, params_reader)
      return nil unless defn.parameters.nil?

      call = single_stmt(defn.body)
      return nil unless call.is_a?(Prism::CallNode) && call.name.to_s == finder_name && call.block.nil? && call.receiver

      nesting = owner.split("::")[0...-1] || []
      model = resolve_const(call.receiver, nesting, models)
      return nil unless model && models.include?(model)

      args = call.arguments&.arguments || []
      return nil unless args.size == 1

      arg = args.first
      return nil unless arg.is_a?(Prism::CallNode) && arg.name == :[] && arg.block.nil?
      return nil unless arg.receiver.is_a?(Prism::CallNode) && arg.receiver.receiver.nil? &&
                        arg.receiver.name.to_s == params_reader && arg.receiver.arguments.nil?

      k_args = arg.arguments&.arguments || []
      return nil unless k_args.size == 1 && k_args.first.is_a?(Prism::SymbolNode)

      key = k_args.first
      return nil unless key.is_a?(Prism::SymbolNode) && segs.include?(key.unescaped)

      model
    end

    # @rbs node: Prism::Node?
    # @rbs nesting: Array[String]
    # @rbs known: Set[String]
    #: (Prism::Node?, Array[String], Set[String]) -> String?
    def self.resolve_const(node, nesting, known)
      raw = normalized_const(node) or return nil
      return raw if root_const?(node)

      nesting.length.downto(0) do |len|
        cand = [*nesting.first(len), raw].join("::")
        return cand if known.include?(cand)
      end
      raw
    end

    # @rbs node: Prism::Node?
    #: (Prism::Node?) -> bool
    def self.root_const?(node)
      cur = node
      while cur.is_a?(Prism::ConstantPathNode)
        return true if cur.parent.nil?

        cur = cur.parent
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

    # @rbs body: Prism::Node?
    #: (Prism::Node?) -> Prism::Node?
    def self.single_stmt(body)
      return nil unless body
      return body.body.size == 1 ? body.body.first : nil if body.is_a?(Prism::StatementsNode)

      body
    end
  end
end
