# frozen_string_literal: true

module Sigfactory
  # Experimental only. H_lookup assumes that the direct callers are
  # exhaustive and the observed module remains unchanged after boot.
  module BoundedLookup
    module_function

    def narrow(rows, texts, facts)
      return rows unless facts.read_from == "app"

      calls = []
      sites = {}
      texts.each do |path, text|
        parsed = Prism.parse(text)
        return rows unless parsed.success?

        walk(parsed.value, nil, false) do |node, method, nested|
          calls << node
          next unless %i[prepend public_send].include?(node.name)

          key = [path, node.location.start_offset, node.name]
          sites[key] = sites.key?(key) ? nil : [node, method, nested]
        end
      end
      rows.filter_map do |row|
        next row if row.def || row.names || row.owners
        kind = row.label == "public_send of a computed name" ? :public_send : :prepend
        call, method, nested = sites[[row.path, row.offset, kind]]
        next row unless call

        if row.label == "public_send of a computed name" && forwarded?(call, method, calls)
          next
        end
        if !nested && row.label.start_with?("prepend of ") && call.name == :prepend
          names = footprint(call, facts, rows)
          next row.with(names:) if names
        end
        row
      end
    end

    def walk(node, method, nested, &block)
      nested = true if node.is_a?(Prism::ClassNode) || node.is_a?(Prism::ModuleNode) || node.is_a?(Prism::SingletonClassNode)
      method = node if node.is_a?(Prism::DefNode)
      yield node, method, nested if node.is_a?(Prism::CallNode)
      node.compact_child_nodes.each { |child| walk(child, method, nested, &block) }
    end

    def footprint(call, facts, rows)
      args = call.arguments&.arguments
      return unless args&.one? && args.first.is_a?(Prism::ConstantReadNode) && !call.block

      name = args.first.name.to_s
      space = facts.namespace(name)
      return unless space && space.kind == "module" && space.prepends.empty? && space.includes.empty?
      return unless space.generated_methods.empty? && space.gem_methods.empty?
      names = space.defined_methods.reject(&:singleton).map(&:name)
      return if names.empty? || names.include?("method_missing")
      own = rows.select { |r| r.owners&.include?(name) && r.singleton != true }
      return unless own.all? { |r| r.def && r.names } && own.flat_map(&:names).sort == names.sort

      names
    end

    def forwarded?(call, method, calls)
      return false unless method&.receiver.is_a?(Prism::SelfNode) && call.name == :public_send && !call.block
      selector = call.arguments&.arguments&.first
      return false unless selector.is_a?(Prism::LocalVariableReadNode) && selector.depth.zero?
      params = method.parameters&.requireds
      return false unless params && params.all? { _1.is_a?(Prism::RequiredParameterNode) }
      return false unless method.parameters.compact_child_nodes == params
      index = params.index { _1.name == selector.name }
      return false unless index

      # No writes, block capture, binding access, or reuse of the selector.
      nodes = [method.body].compact
      nodes.each { |node| nodes.concat(node.compact_child_nodes) }
      return false if nodes.any? { |node| node.is_a?(Prism::CallNode) && %i[binding eval local_variable_set].include?(node.name) }
      return false unless nodes.select { |n| n.respond_to?(:name) && n.name == selector.name } == [selector]

      return false if calls.any? do |node|
        next false unless Redefined::SENDS.include?(node.name) || Redefined::METHOD_OBJECTS.include?(node.name)

        argument = node.arguments&.arguments&.first
        (argument.is_a?(Prism::SymbolNode) || argument.is_a?(Prism::StringNode)) && argument.unescaped == method.name.to_s
      end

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
