# frozen_string_literal: true
# rbs_inline: enabled

module Sigfactory
  # Experimental only. H_lookup assumes that the direct callers are
  # exhaustive and the observed module remains unchanged after boot.
  module BoundedLookup
    #: (Array[Redefined::Definition], Hash[String, String], Facts, observed: Array[Parameters::Call]) -> Array[Redefined::Definition]
    def self.narrow(rows, texts, facts, observed:)
      return rows unless facts.read_from == "app"

      accessors = ClosedWorld::SENDS + ClosedWorld::METHOD_OBJECTS + %i[try try! enum_for to_enum to_proc]
      assigned = Set.new #: Set[Symbol]
      unknown_proc = false
      references = Set.new #: Set[String]
      calls = [] #: Array[Prism::CallNode]
      paths = {} #: Hash[Integer, String]
      sites = {} #: Hash[[String, Integer, Symbol], [Prism::CallNode, Prism::DefNode?, bool]?]
      texts.each do |path, text|
        parsed = Prism.parse(text)
        return rows unless parsed.success?

        assigned.merge(Redefined.assigned_constants([parsed.value]))

        # A computed symbol can dispatch the wrapper with the remaining
        # yielded arguments. A named block forwarded unchanged is not
        # itself a new conversion site.
        unknown_proc ||= Redefined.computed_proc?(parsed.value, nil)
        walk(parsed.value, nil, false) do |node, method, nested|
          if node.is_a?(Prism::SymbolNode) || node.is_a?(Prism::StringNode)
            references << node.unescaped
          end
          # A literal dispatcher can still consume a computed selector
          # supplied at invocation, including a block passed to super.
          symbol = case node
                   when Prism::BlockArgumentNode then node.expression
                   when Prism::CallNode then node.receiver if node.name == :to_proc
                   end
          unknown_proc = true if symbol.is_a?(Prism::SymbolNode) && accessors.any? { _1.to_s == symbol.unescaped }
          # Super reaches a same-name ancestor without a CallNode.
          # Its actual selector may differ from the direct caller's.
          if method && (node.is_a?(Prism::SuperNode) || node.is_a?(Prism::ForwardingSuperNode))
            references << method.name.to_s
          end
          next unless node.is_a?(Prism::CallNode)

          calls << node
          paths[node.object_id] = path
          next unless %i[prepend public_send attr_accessor attr_reader].include?(node.name)

          key = [path, node.location.start_offset, node.name] #: [String, Integer, Symbol]
          sites[key] = sites.key?(key) ? nil : [node, method, nested]
        end
      end
      # A deferred prepend resolves its constant when the hook runs.
      # A reflective setter can hide the name behind another dispatch.
      setters = Redefined::CONSTANT_SETTERS
      rebound = setters.any? { references.include?(_1.to_s) } || calls.any? { setters.include?(_1.name) }
      # @type var bounded: Array[Redefined::Definition]
      bounded = rows.filter_map do |row|
        next row if row.def || row.names || row.owners
        kind = row.label == "public_send of a computed name" ? :public_send : :prepend
        site = sites[[row.path, row.offset, kind]] or next row
        call, method, nested = site

        if !rebound && !unknown_proc && row.label == "public_send of a computed name" && method && !references.include?(method.name.to_s) && forwarded?(call, method, calls, accessors)
          next row unless resolved?(call, method, row.path, rows, calls, paths, observed, facts, assigned)
          next
        end
        if !nested && !rebound && row.label.start_with?("prepend of ") && call.name == :prepend
          names = footprint(call, facts, rows, assigned)
          next row.with(names:) if names
        end
        row
      end
      # Literal selectors do not pin the implementation they call. Refuse
      # the entire relaxation if any retained row could install a hook or
      # a custom target, even on a receiver whose class is not yet known.
      protected_names = %w[first last public_send method_missing prepend prepend_features prepended]
      # A splatted attribute list can match every name syntactically.
      # Only the hook screen can use the boot inventory here. Do not
      # remove the row from ordinary replacement checks.
      effects = bounded.reject do |row|
        next false unless %w[attr_reader attr_accessor].include?(row.label) && row.names.nil?
        owners = row.owners
        next false unless owners && owners.one? && row.singleton == false
        site = sites[[row.path, row.offset, row.label.to_sym]]
        next false unless site
        macro = site.first
        next false if macro.receiver || macro.block
        args = macro.arguments&.arguments
        next false unless args && args.one?
        splat = args.first
        next false unless splat.is_a?(Prism::SplatNode) && splat.expression.is_a?(Prism::ConstantReadNode)

        owners.all? do |owner|
          space = facts.namespace(owner)
          space && !space.defined_methods.empty? && space.gem_methods.empty? && (space.defined_methods + space.generated_methods).none? do |method|
            !method.singleton && protected_names.include?(method.name)
          end
        end
      end
      return rows if protected_names.any? { ClosedWorld.may_define?(texts, _1, definitions: effects) }

      bounded
    end

    #: (Prism::Node, Prism::DefNode?, bool) { (Prism::Node, Prism::DefNode?, bool) -> void } -> void
    def self.walk(node, method, nested, &block)
      nested = true if node.is_a?(Prism::ClassNode) || node.is_a?(Prism::ModuleNode) || node.is_a?(Prism::SingletonClassNode)
      method = node if node.is_a?(Prism::DefNode)
      yield node, method, nested
      node.compact_child_nodes.each { |child| walk(child, method, nested, &block) }
    end

    #: (Prism::CallNode, Facts, Array[Redefined::Definition], Set[Symbol]) -> Array[String]?
    def self.footprint(call, facts, rows, assigned)
      args = call.arguments&.arguments
      return unless args&.one? && !call.block
      constant = args.first
      return unless constant.is_a?(Prism::ConstantReadNode)

      return if assigned.include?(constant.name)

      name = constant.name.to_s
      space = facts.namespace(name)
      return unless space && space.kind == "module" && space.prepends.empty? && space.includes.empty?
      return unless space.generated_methods.empty? && space.gem_methods.empty?
      return if space.defined_methods.any? { _1.singleton && %w[prepend_features prepended].include?(_1.name) }
      names = space.defined_methods.reject(&:singleton).map(&:name)
      return if names.empty? || names.include?("method_missing")
      own = rows.select { |r| r.owners&.include?(name) && r.singleton != true }
      return unless own.all? { |r| r.def && r.names } && own.flat_map(&:names).sort == names.sort

      names
    end

    # A same-spelled call on another class cannot witness a wrapper.
    # Require one checker entry per source line, with no extra entries.
    #: (Prism::CallNode, Prism::DefNode, String, Array[Redefined::Definition], Array[Prism::CallNode], Hash[Integer, String], Array[Parameters::Call], Facts, Set[Symbol]) -> bool
    def self.resolved?(call, method, path, rows, calls, paths, observed, facts, assigned)
      selector = call.arguments&.arguments&.first
      return false unless selector.is_a?(Prism::LocalVariableReadNode)
      params = method.parameters&.requireds or return false
      index = params.index { _1.is_a?(Prism::RequiredParameterNode) && _1.name == selector.name }
      return false unless index
      name = method.name.to_s
      definitions = rows.select { |r| r.def && r.singleton && r.names&.include?(name) }
      return false unless definitions.one?
      definition = definitions.fetch(0)
      owners = definition.owners
      return false unless owners && owners.one? && definition.path == path && definition.offset == method.location.start_offset

      # The checker may be reading a declaration for a different method
      # with the same arity. Match the selector slot to the boot inventory.
      path_name = owners.fetch(0)
      return false if path_name.split("::").any? { assigned.include?(_1.to_sym) }
      space = facts.namespace(path_name)
      return false unless space && space.gem_methods.empty? && space.extends.empty?
      return false if space.generated_methods.any? { _1.singleton && _1.name == name }
      candidates = space.defined_methods.select { _1.singleton && _1.name == name }
      return false unless candidates.one?
      wrapper = candidates.fetch(0)
      return false unless wrapper.visibility == "public" && wrapper.parameters.size == params.size
      return false unless params.each_with_index.all? do |param, position|
        reflected = wrapper.parameters.fetch(position)
        param.is_a?(Prism::RequiredParameterNode) && reflected.kind == "req" && reflected.name == param.name.to_s
      end

      owner = "::#{path_name}"
      expected = calls.select { _1.name == method.name }.map { |c| [paths.fetch(c.object_id), c.location.start_line] }
      return false unless expected.uniq.size == expected.size
      actual = observed.select { _1.name == name }
      return false unless actual.map { |c| [c.path, c.line] }.sort == expected.sort

      actual.all? do |c|
        c.arguments.size == params.size && c.arguments.fetch(index).first == "sym" &&
          c.kind == "typed" && c.receiver_type == "singleton(#{owner})" &&
          c.reached == ["#{owner}.#{name}"] && !c.spread && c.keywords.empty?
      end
    end

    #: (Prism::CallNode, Prism::DefNode?, Array[Prism::CallNode], Array[Symbol]) -> bool
    def self.forwarded?(call, method, calls, accessors)
      return false unless method && method.receiver.is_a?(Prism::SelfNode) && call.name == :public_send && !call.block
      selector = call.arguments&.arguments&.first
      return false unless selector.is_a?(Prism::LocalVariableReadNode) && selector.depth.zero?
      parameters = method.parameters or return false
      params = parameters.requireds
      return false unless params.all? { _1.is_a?(Prism::RequiredParameterNode) }
      return false unless parameters.compact_child_nodes == params
      index = params.index { _1.is_a?(Prism::RequiredParameterNode) && _1.name == selector.name }
      return false unless index

      # No writes, block capture, binding access, or reuse of the selector.
      nodes = [method.body].compact #: Array[Prism::Node]
      nodes.each { |node| nodes.concat(node.compact_child_nodes) }
      return false if nodes.any? { |node| node.is_a?(Prism::CallNode) && %i[binding eval local_variable_set].include?(node.name) }
      return false if nodes.any? do |node|
        case node
        when Prism::LocalVariableReadNode
          !node.equal?(selector) && node.name == selector.name
        when Prism::LocalVariableWriteNode, Prism::LocalVariableTargetNode,
             Prism::LocalVariableOperatorWriteNode, Prism::LocalVariableOrWriteNode,
             Prism::LocalVariableAndWriteNode, Prism::MatchWriteNode, Prism::BlockNode,
             Prism::DefNode, Prism::LambdaNode
          true
        else
          false
        end
      end

      # Deferred enumeration, a method object or try can invoke this
      # wrapper without a direct CallNode naming it. A literal dispatcher
      # can also enter a second dispatch with a computed selector.
      return false if calls.any? do |other|
        next false if other.equal?(call) || other.name == :to_proc || !accessors.include?(other.name)

        key = other.arguments&.arguments&.first
        next true unless key.is_a?(Prism::SymbolNode) || key.is_a?(Prism::StringNode)

        accessors.any? { _1.to_s == key.unescaped }
      end

      # A symbol or string naming the wrapper can be used for a method
      # object, an alias, or indirect dispatch. The caller rejects these.
      uses = calls.select { _1.name == method.name }
      !uses.empty? && uses.all? do |use|
        args = use.arguments&.arguments
        args && args.size == params.size && !use.block &&
          args.none? { _1.is_a?(Prism::SplatNode) || _1.is_a?(Prism::ForwardingArgumentsNode) } &&
          args[index].is_a?(Prism::SymbolNode) && %w[first last].include?(args[index].unescaped)
      end
    end
  end
end
