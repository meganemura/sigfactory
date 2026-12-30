# frozen_string_literal: true

require_relative "active_bodies"
require_relative "truth_slice"

module Chain
  class SingletonPaths < ActiveBodies::Returns
    def required_evidence = :singleton_path

    def constants_for(receiver,ctx)
      return [receiver] if Prism::ConstantReadNode===receiver || Prism::ConstantPathNode===receiver
      return unless Prism::LocalVariableReadNode===receiver || Prism::ParenthesesNode===receiver ||
        Prism::IfNode===receiver || Prism::UnlessNode===receiver
      flow = @flows[ctx.last] ||= TruthSlice.analyze(ctx.last)
      terms = flow&.values&.fetch(receiver,nil)
      return unless terms && !terms.empty? && terms.all? { |t| Prism::ConstantReadNode===t || Prism::ConstantPathNode===t }
      events[@current] << :alias_path
      terms.to_a
    end

    def send_result(node,ctx)
      previous = @caller
      return super if node.attribute_write? || node.block
      constants = constants_for(node.receiver,ctx)
      return super unless constants
      @caller = ctx
      @needs.merge(%i[constant_identity singleton_path fixed_definitions])
      events[@current] << :constant_send
      constants.flat_map do |expr|
        type = seed(expr,ctx.first)
        throw :stop,:constant unless type&.start_with?("singleton(::")
        host = type.delete_prefix("singleton(::").delete_suffix(")")
        entry = lookup(host,true,node.name.to_s)
        throw :stop,:singleton_lookup unless entry
        events[@current] << (entry.first==host ? :own : :inherited)
        invoke(host,true,node,ctx[3])
      end.uniq
    ensure
      @caller = previous
    end

    # Continue after the defining owner but leave self on the original
    # singleton. Only traverse a closed zero-argument application body.
    def value(node,ctx)
      return super unless Prism::SuperNode===node || Prism::ForwardingSuperNode===node
      key,host,eigen,depth,body = ctx
      throw :stop,:super_context unless eigen && depth.positive? && !body.parameters &&
        !node.block && (!node.respond_to?(:arguments) || !node.arguments) && @frame && !@frame.node.block
      chain = @modules.dig(host,"itself") || []
      owner = key.first.delete_prefix("::")
      marker = key[1] ? "<#{owner}>" : owner
      throw :stop,:chain unless chain.count(marker)==1
      name = key.last
      base,side,info = lookup_chain(chain.drop(chain.index(marker)+1),name)
      throw :stop,:super_lookup unless Array===info && info[2]==name && info.first.to_s.start_with?("/runbox/app/app/")
      parent = ["::#{base}",side,name]
      rows = @targets.fetch(method_id(parent),[])
      throw :stop,:super_body unless rows.one? && rows.first.last==info.first &&
        rows.first[1].location.start_line==info[1] && !rows.first[1].parameters
      events[@current] << :parent
      @needs << :singleton_super
      summarize(rows.first[1],parent,host,true,depth+1)
    end
  end
end
