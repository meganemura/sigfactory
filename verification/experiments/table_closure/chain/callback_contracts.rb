# frozen_string_literal: true

require_relative "receiver_arms"

module Chain
  class FixedContracts
    def ignores_result?(method,callback)
      result = callback.return_type
      return true if %w[void top].include?(result.to_s)
      return false unless RBS::Types::Variable===result
      return false unless method.type_params.one? && method.type_params.first.name==result.name &&
        !method.type_params.first.upper_bound
      return false if method.type.free_variables.include?(result.name) || method.block.self_type
      !callback.with_return_type(RBS::Parser.parse_type("void")).free_variables.include?(result.name)
    end

    def independent_callback(types,actual,receiver,implicit=Set.new)
      matches = select(types,actual.size,[],block:true,intermediate: :signatures)
      return unless matches && matches.all? do |m|
        f = m.type
        callback = m.block.type
        RBS::Types::Function===callback && ignores_result?(m,callback) &&
          f.return_type.free_variables.empty? && f.trailing_positionals.empty? &&
          f.required_positionals.map { |p| p.type.to_s }==actual
      end
      select(matches,actual.size,[],block:true,receiver:receiver,implicit:implicit)
    end

    def callback(owner,side,msg,actual,receiver)
      name = RBS::TypeName.parse("::#{owner}")
      return unless @env.class_decls.key?(name)
      definition = side ? @builder.build_singleton(name) : @builder.build_instance(name)
      method = definition.methods[msg.to_sym]
      return unless method && method.defined_in==name
      types = method.method_types
      return if @signature_dir && !types.all? { |m| m.location&.buffer&.name.to_s.start_with?("#{@signature_dir}/") }
      values,sigs = independent_callback(types,actual,receiver,implicit_nil(method))
      [values,sigs.map { |s| [owner,side,msg,s] }] if values
    rescue RBS::BaseError
      nil
    end
  end

  class CallbackContracts < ActiveBodies::Returns
    include ReceiverArms::Terms
    include OrderedSlice::Reads
    def required_evidence = :callback_contract

    def invoke(host,eigen,node,depth)
      return super unless Prism::BlockNode===node.block
      msg = node.name.to_s
      throw :stop,:dynamic if Requirements::REFLECTION.include?(node.name) || node.name==:method_missing
      owner,side,info = lookup(host,eigen,msg)
      return super unless info==0 || (Array===info && info[2]==msg && info.first.to_s.start_with?("/runbox/gems/"))
      events[@current] << :library_callback
      throw :stop,:escape if ResponseRoute.nodes(node.block).any? { |n| %i[break_node return_node retry_node redo_node].include?(n.type) }
      actual = (node.arguments&.arguments || []).map { |arg| LITERALS.fetch(arg.type) { throw :stop,:argument } }
      args = [owner,side,msg,actual,eigen ? nil : "::#{host}"]
      result = if info==0
                 @pins.callback(*args)
               else
                 @pins.gem_contract(info.first,owner,side,msg) { |bundle| bundle.callback(*args) }
               end
      throw :stop,:callback_contract unless Array===result
      values,sigs = result
      throw :stop,:incomplete if values.empty? || !values.all? { |v| Graph.exact?(v) }
      events[@current] << :matched_callback
      @needs.merge(%i[callback_contract fixed_definitions rbs])
      @used.merge(sigs)
      values.to_a
    end
  end
end
