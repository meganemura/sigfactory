# frozen_string_literal: true

require_relative "nominal_contracts"

module Chain
  # A block input is independent of the result of that block. Require
  # all possible no-argument overloads to yield exactly one positional
  # input whose type is fully known after class parameter substitution.
  class FixedContracts
    def yielded_input(receiver,message)
      return unless RBS::Types::ClassInstance === receiver && @env.class_decls.key?(receiver.name)
      definition = @builder.build_instance(receiver.name)
      method = definition.methods[message.to_sym]
      return unless method && method.defined_in == receiver.name
      return unless definition.type_params.size == receiver.args.size
      substitution = RBS::Substitution.build(definition.type_params,receiver.args)
      results = []
      method.method_types.each do |m|
        f = m.type
        return unless RBS::Types::Function === f
        next unless m.block && f.required_positionals.empty? && f.trailing_positionals.empty? && f.required_keywords.empty?
        return if m.to_s.match?(/\buntyped\b/) || m.block.self_type
        block = m.block.sub(substitution).type
        return unless RBS::Types::Function === block && block.required_positionals.one? &&
          block.optional_positionals.empty? && !block.rest_positionals && block.trailing_positionals.empty? &&
          block.required_keywords.empty? && block.optional_keywords.empty? && !block.rest_keywords
        results << [block.required_positionals.first.type,[receiver.name.to_s,false,message,m.to_s]]
      end
      results unless results.empty?
    rescue RBS::BaseError
      nil
    end
  end

  module YieldOrigins
    def setup(tree,lines,rbs)
      super
      @yield_sources = {}.compare_by_identity
      defs.each do |key,ds|
        next unless ds.one?
        ResponseRoute.nodes(ds.first).grep(Prism::CallNode).each do |call|
          b = call.block
          next unless Prism::BlockNode === b && call.receiver && !call.arguments && !call.safe_navigation?
          next unless Prism::BlockParametersNode === b.parameters && b.parameters.locals.empty?
          params = b.parameters.parameters
          next unless params && params.compact_child_nodes.one? && params.requireds.one?
          param = params.requireds.first
          next unless Prism::RequiredParameterNode === param && b.body
          parts = ResponseRoute.nodes(b.body)
          next if parts.any? { |n| %i[block_node lambda_node def_node class_node module_node].include?(n.type) ||
            (n.type.to_s.match?(/local_variable_.*(write|target)/) && n.name == param.name) }
          parts.grep(Prism::LocalVariableReadNode).each do |read|
            @yield_sources[read] = [call,key] if read.depth.zero? && read.name == param.name
          end
        end
      end
      self
    end

    def yielded_types(node)
      call,key = @yield_sources.fetch(node)
      throw :unknown unless key == @key && @rbs
      recv = call.receiver
      id = case recv
           when Prism::InstanceVariableReadNode
             throw :unknown if key[1] || @dynamic.include?(key.first)
             @needs.merge(%i[field_identity all_stores after_initialization])
             field(key,recv.name)
           when Prism::LocalVariableReadNode
             throw :unknown if !recv.depth.zero? || @written.include?(recv.name)
             parameter_id(key,recv.name)
           when Prism::CallNode
             dest, = resolve(recv,key,@locations)
             method_id(dest) if dest
           end
      throw :unknown unless id
      fetch_types(id)
      @needs.merge(%i[fixed_definitions rbs argument_binding])
      @known.fetch(id).types.reduce(Set.new) do |out,text|
        receiver = RBS::Parser.parse_type(text,require_eof: true)
        throw :unknown unless RBS::Types::ClassInstance === receiver
        name = receiver.name.to_s
        owner,eigen,info = stable_entry(name,call.copy(block: nil))
        throw :unknown unless info == 0 && !eigen && owner == name.delete_prefix("::")
        inputs = @rbs.yielded_input(receiver,call.name.to_s) || throw(:unknown)
        @signatures |= inputs.map(&:last)
        out | inputs.flat_map { |type,_| members(type) }.to_set
      end
    rescue RBS::ParsingError
      throw :unknown
    end
  end
end
