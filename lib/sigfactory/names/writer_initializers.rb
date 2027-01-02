# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require "set"
require_relative "../trees"

module Sigfactory
  # Finds library classes whose `initialize(**values)` only calls attribute
  # writers on `self` for the keys of `values` (directly or through one mixed-in
  # helper method), with no other dynamic dispatch or escaping of `values`.
  #
  # Pure: Prism AST analysis over library texts only.
  module WriterInitializers
    SEND_CALLS = %i[send public_send __send__].to_set.freeze #: Set[Symbol]
    FORBIDDEN = %i[
      eval class_eval module_eval instance_eval instance_exec class_exec module_exec
      define_method define_singleton_method alias_method remove_method undef_method
      instance_variable_get instance_variable_set remove_instance_variable
      class_variable_get class_variable_set const_get const_set remove_const
      refine using try try! method public_method singleton_method
      load require require_relative
      attr_reader attr_writer attr_accessor attr
      prepend extend
    ].to_set.freeze #: Set[Symbol]
    CORE_NAMES = %w[Object BasicObject Kernel Module Class Hash Array Symbol String Enumerable Integer Exception StandardError Struct Data].to_set.freeze #: Set[String]

    # @rbs texts: Hash[String, String]
    #: (Hash[String, String]) -> Array[String]
    def self.classes(texts)
      return [] if unsafe_library?(texts)

      found_classes = {} #: Hash[String, { defs: Hash[String, Array[Prism::DefNode]], includes: Array[String], unsafe: bool }]
      found_modules = {} #: Hash[String, { defs: Hash[String, Array[Prism::DefNode]], includes: Array[String], unsafe: bool }]
      texts.each_value do |text|
        parsed = Trees.of(text)
        return [] unless parsed.success?

        collect(parsed.value, [], found_classes, found_modules)
      end

      found_classes.filter_map do |name, info|
        next if info[:unsafe]
        next unless safe_writer_init?(info, found_modules)

        name
      end.sort
    end

    # Checks whether app texts reopen a writer-initializer class, override
    # dispatch/container methods it relies on, or use dynamic patching on it.
    # @rbs app_texts: Hash[String, String]
    # @rbs names: Array[String]
    #: (Hash[String, String], Array[String]) -> Array[String]
    def self.filter_for_app(app_texts, names)
      return [] if names.empty?

      disqualified = Set.new #: Set[String]
      global_unsafe = false
      watched_defs = %w[send public_send __send__ each keys to_s + []].to_set
      targets = names.to_set
      app_texts.each_value do |text|
        parsed = Trees.parse(text)
        stack = [[parsed.value, []]] #: Array[[Prism::Node, Array[String]]]
        while (node, nesting = stack.pop)
          case node
          when Prism::ClassNode, Prism::ModuleNode
            resolved = resolve_const(node.constant_path, nesting)
            disqualified << resolved if resolved && targets.include?(resolved)
            global_unsafe = true if resolved && CORE_NAMES.include?(resolved)
            child_nesting = resolved ? resolved.split("::") : nesting
            node.body&.compact_child_nodes&.each { stack << [_1, child_nesting] }
          when Prism::SingletonClassNode
            resolved = resolve_const(node.expression, nesting)
            disqualified << resolved if resolved && targets.include?(resolved)
            global_unsafe = true if resolved && CORE_NAMES.include?(resolved)
            node.body&.compact_child_nodes&.each { stack << [_1, nesting] }
          when Prism::DefNode
            global_unsafe = true if watched_defs.include?(node.name.to_s)
            if node.receiver
              resolved = resolve_const(node.receiver, nesting)
              disqualified << resolved if resolved && targets.include?(resolved)
            end
            node.compact_child_nodes.each { stack << [_1, nesting] }
          when Prism::AliasMethodNode
            global_unsafe = true
          when Prism::ConstantWriteNode
            disqualified << node.name.to_s if targets.include?(node.name.to_s)
            global_unsafe = true if CORE_NAMES.include?(node.name.to_s)
            node.compact_child_nodes.each { stack << [_1, nesting] }
          when Prism::ConstantPathWriteNode
            resolved = resolve_const(node.target, nesting)
            disqualified << resolved if resolved && targets.include?(resolved)
            global_unsafe = true if resolved && CORE_NAMES.include?(resolved)
            node.compact_child_nodes.each { stack << [_1, nesting] }
          when Prism::CallNode
            if %i[include prepend extend class_eval module_eval instance_eval define_method define_singleton_method alias_method send public_send __send__].include?(node.name) && node.receiver
              resolved = resolve_const(node.receiver, nesting)
              disqualified << resolved if resolved && targets.include?(resolved)
              global_unsafe = true if resolved && CORE_NAMES.include?(resolved)
            end
            node.compact_child_nodes.each { stack << [_1, nesting] }
          else
            node.compact_child_nodes.each { stack << [_1, nesting] }
          end
        end
      end
      return [] if global_unsafe

      names.reject { disqualified.include?(_1) }
    end

    # @rbs texts: Hash[String, String]
    #: (Hash[String, String]) -> bool
    def self.unsafe_library?(texts)
      texts.each_value do |text|
        parsed = Trees.of(text)
        return true unless parsed.success?

        return true if scan_unsafe(parsed.value, [], inside_type: false)
      end
      false
    end

    # @rbs node: Prism::Node
    # @rbs nesting: Array[String]
    # @rbs inside_type: bool
    #: (Prism::Node, Array[String], inside_type: bool) -> bool
    def self.scan_unsafe(node, nesting, inside_type:)
      case node
      when Prism::ClassNode, Prism::ModuleNode
        name = resolve_const(node.constant_path, nesting)
        return true if name.nil? || CORE_NAMES.include?(name)

        body = node.body
        return false unless body

        scan_unsafe(body, name.split("::"), inside_type: true)
      when Prism::SingletonClassNode
        # Reject any `class << ...` in library texts (e.g. `class << Form`).
        true
      when Prism::ConstantWriteNode, Prism::ConstantPathWriteNode, Prism::AliasMethodNode, Prism::AliasGlobalVariableNode
        true
      when Prism::DefNode
        # Reject top-level defs or singleton defs (`def Form.new`, `def Filling.included`).
        return true if !inside_type || !node.receiver.nil?

        node.body ? scan_unsafe(node.body, nesting, inside_type: true) : false
      when Prism::CallNode
        return true if FORBIDDEN.include?(node.name)
        return true if node.name == :include && !(inside_type && node.receiver.nil?)

        node.compact_child_nodes.any? { scan_unsafe(_1, nesting, inside_type:) }
      else
        node.compact_child_nodes.any? { scan_unsafe(_1, nesting, inside_type:) }
      end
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

    # @rbs node: Prism::Node
    # @rbs nesting: Array[String]
    # @rbs classes: Hash[String, { defs: Hash[String, Array[Prism::DefNode]], includes: Array[String], unsafe: bool }]
    # @rbs modules: Hash[String, { defs: Hash[String, Array[Prism::DefNode]], includes: Array[String], unsafe: bool }]
    #: (Prism::Node, Array[String], Hash[String, { defs: Hash[String, Array[Prism::DefNode]], includes: Array[String], unsafe: bool }], Hash[String, { defs: Hash[String, Array[Prism::DefNode]], includes: Array[String], unsafe: bool }]) -> void
    def self.collect(node, nesting, classes, modules)
      case node
      when Prism::ClassNode
        name = resolve_const(node.constant_path, nesting)
        return unless name

        info = (classes[name] ||= { defs: {}, includes: [], unsafe: false })
        info[:unsafe] = true if node.superclass && node.superclass.slice.delete_prefix("::") != "Object"
        scan_body(node.body, info) if node.body
      when Prism::ModuleNode
        name = resolve_const(node.constant_path, nesting)
        return unless name

        info = (modules[name] ||= { defs: {}, includes: [], unsafe: false })
        scan_body(node.body, info) if node.body
      else
        node.compact_child_nodes.each { collect(_1, nesting, classes, modules) }
      end
    end

    # @rbs node: Prism::Node
    # @rbs info: { defs: Hash[String, Array[Prism::DefNode]], includes: Array[String], unsafe: bool }
    #: (Prism::Node, { defs: Hash[String, Array[Prism::DefNode]], includes: Array[String], unsafe: bool }) -> void
    def self.scan_body(node, info)
      case node
      when Prism::StatementsNode
        node.body.each { scan_body(_1, info) }
      when Prism::DefNode
        if node.receiver.nil?
          (info[:defs][node.name.to_s] ||= []) << node
          info[:unsafe] = true if %i[method_missing respond_to_missing?].include?(node.name)
        else
          info[:unsafe] = true
        end
      when Prism::CallNode
        if node.name == :include && node.receiver.nil? && node.block.nil?
          args = node.arguments&.arguments || []
          args.each do |arg|
            name = resolve_const(arg, [])
            name ? info[:includes] << name : info[:unsafe] = true
          end
        else
          info[:unsafe] = true
        end
      else
        info[:unsafe] = true
      end
    end

    # @rbs info: { defs: Hash[String, Array[Prism::DefNode]], includes: Array[String], unsafe: bool }
    # @rbs modules: Hash[String, { defs: Hash[String, Array[Prism::DefNode]], includes: Array[String], unsafe: bool }]
    #: ({ defs: Hash[String, Array[Prism::DefNode]], includes: Array[String], unsafe: bool }, Hash[String, { defs: Hash[String, Array[Prism::DefNode]], includes: Array[String], unsafe: bool }]) -> bool
    def self.safe_writer_init?(info, modules)
      init_defs = info[:defs]["initialize"]
      return false unless init_defs&.size == 1
      return false unless info[:defs].size == 1

      helper_defs = {} #: Hash[String, Array[Prism::DefNode]]
      info[:includes].each do |mod_name|
        mod = modules[mod_name]
        return false unless mod && !mod[:unsafe] && mod[:includes].empty?

        mod[:defs].each { |k, v| (helper_defs[k] ||= []).concat(v) }
      end

      init_def = init_defs.first
      params = init_def.parameters or return false
      return false unless params.requireds.empty? && params.optionals.empty? && params.rest.nil? && params.posts.empty? && params.keywords.empty? && params.block.nil?

      kwrest = params.keyword_rest
      return false unless kwrest.is_a?(Prism::KeywordRestParameterNode) && kwrest.name

      param_name = kwrest.name
      body = init_def.body or return false
      stmt = single_stmt(body) or return false

      return true if helper_defs.empty? && writer_loop?(stmt, param_name)

      if stmt.is_a?(Prism::CallNode) && (stmt.receiver.nil? || stmt.receiver.is_a?(Prism::SelfNode)) && stmt.block.nil?
        args = stmt.arguments&.arguments || []
        first_arg = args.first
        return false unless args.size == 1 && first_arg.is_a?(Prism::LocalVariableReadNode) && first_arg.name == param_name

        hdefs = helper_defs[stmt.name.to_s]
        return false unless hdefs&.size == 1 && helper_defs.size == 1

        hdef = hdefs.first
        hparams = hdef.parameters or return false
        return false unless hparams.requireds.size == 1 && hparams.optionals.empty? && hparams.rest.nil? && hparams.posts.empty? && hparams.keywords.empty? && hparams.keyword_rest.nil? && hparams.block.nil?

        hp = hparams.requireds.first
        return false unless hp.is_a?(Prism::RequiredParameterNode) && hdef.body

        hstmt = single_stmt(hdef.body) or return false
        return writer_loop?(hstmt, hp.name)
      end
      false
    end

    # @rbs node: Prism::Node
    #: (Prism::Node) -> Prism::Node?
    def self.single_stmt(node)
      return node.body.first if node.is_a?(Prism::StatementsNode) && node.body.size == 1

      node unless node.is_a?(Prism::StatementsNode)
    end

    # @rbs stmt: Prism::Node
    # @rbs hash_var: Symbol
    #: (Prism::Node, Symbol) -> bool
    def self.writer_loop?(stmt, hash_var)
      if stmt.is_a?(Prism::CallNode) && stmt.name == :each && stmt.arguments.nil? &&
         stmt.receiver.is_a?(Prism::LocalVariableReadNode) && stmt.receiver.name == hash_var
        block = stmt.block
        return false unless block.is_a?(Prism::BlockNode) && block.body

        bparams = block.parameters
        return false unless bparams.is_a?(Prism::BlockParametersNode) && bparams.parameters && bparams.locals.empty?

        reqs = bparams.parameters.requireds
        return false unless reqs.size == 2 && bparams.parameters.optionals.empty? && bparams.parameters.rest.nil? && bparams.parameters.posts.empty? && bparams.parameters.keywords.empty? && bparams.parameters.keyword_rest.nil? && bparams.parameters.block.nil?

        k_param, v_param = reqs[0], reqs[1]
        return false unless k_param.is_a?(Prism::RequiredParameterNode) && v_param.is_a?(Prism::RequiredParameterNode)

        body_stmt = single_stmt(block.body) or return false
        return send_writer?(body_stmt, k_param.name, v_param.name, hash_var, nil)
      elsif stmt.is_a?(Prism::ForNode)
        index = stmt.index
        coll = stmt.collection
        return false unless index.is_a?(Prism::LocalVariableTargetNode)
        return false unless coll.is_a?(Prism::CallNode) && coll.name == :keys && coll.arguments.nil? && coll.block.nil? &&
                            coll.receiver.is_a?(Prism::LocalVariableReadNode) && coll.receiver.name == hash_var

        stmts = stmt.statements&.body || []
        return false unless stmts.size == 1 || stmts.size == 2

        if stmts.size == 1
          send_writer?(stmts[0], index.name, nil, hash_var, nil)
        else
          assign = stmts[0]
          return false unless assign.is_a?(Prism::LocalVariableWriteNode) && writer_name_expr?(assign.value, index.name)
          # Prevent `k = k.to_s + "="; __send__(k, values[k])` shadowing bug.
          return false if assign.name == index.name || assign.name == hash_var

          send_writer?(stmts[1], index.name, nil, hash_var, assign.name)
        end
      else
        false
      end
    end

    # @rbs node: Prism::Node
    # @rbs key_var: Symbol
    # @rbs val_var: Symbol?
    # @rbs hash_var: Symbol
    # @rbs writer_var: Symbol?
    #: (Prism::Node, Symbol, Symbol?, Symbol, Symbol?) -> bool
    def self.send_writer?(node, key_var, val_var, hash_var, writer_var)
      return false unless node.is_a?(Prism::CallNode) && SEND_CALLS.include?(node.name) && node.block.nil? &&
                          (node.receiver.nil? || node.receiver.is_a?(Prism::SelfNode))

      args = node.arguments&.arguments || []
      return false unless args.size == 2

      name_arg, val_arg = args[0], args[1]
      name_ok = if writer_var && name_arg.is_a?(Prism::LocalVariableReadNode) && name_arg.name == writer_var
                  true
                else
                  writer_name_expr?(name_arg, key_var)
                end
      return false unless name_ok

      if val_var && val_arg.is_a?(Prism::LocalVariableReadNode) && val_arg.name == val_var
        true
      elsif val_arg.is_a?(Prism::CallNode) && val_arg.name == :[] && val_arg.block.nil? &&
            val_arg.receiver.is_a?(Prism::LocalVariableReadNode) && val_arg.receiver.name == hash_var
        iargs = val_arg.arguments&.arguments || []
        iargs.size == 1 && iargs[0].is_a?(Prism::LocalVariableReadNode) && iargs[0].name == key_var
      else
        false
      end
    end

    # @rbs node: Prism::Node
    # @rbs key_var: Symbol
    #: (Prism::Node, Symbol) -> bool
    def self.writer_name_expr?(node, key_var)
      case node
      when Prism::InterpolatedSymbolNode, Prism::InterpolatedStringNode
        parts = node.parts
        return false unless parts.size == 2

        first, last = parts[0], parts[1]
        return false unless first.is_a?(Prism::EmbeddedStatementsNode) && last.is_a?(Prism::StringNode) && last.unescaped == "="

        stmts = first.statements&.body || []
        stmts.size == 1 && stmts[0].is_a?(Prism::LocalVariableReadNode) && stmts[0].name == key_var
      when Prism::CallNode
        return false unless node.name == :+ && node.block.nil?

        args = node.arguments&.arguments || []
        return false unless args.size == 1 && args[0].is_a?(Prism::StringNode) && args[0].unescaped == "="

        recv = node.receiver
        recv.is_a?(Prism::CallNode) && recv.name == :to_s && recv.arguments.nil? && recv.block.nil? &&
          recv.receiver.is_a?(Prism::LocalVariableReadNode) && recv.receiver.name == key_var
      else
        false
      end
    end
  end
end
