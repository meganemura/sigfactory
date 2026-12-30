# frozen_string_literal: true

require_relative "split_exits"

module Chain
  class ProducerFrames < ActiveBodies::Returns
    include OrderedSlice::Reads
    include PricedProvider

    def required_evidence = :producer_frame
    def provider_evidence = required_evidence

    def proof(id)
      terms = super
      throw :stop,:unused unless @needs.include?(required_evidence)
      terms
    end

    def bindings(params)
      throw :stop,:missing_parameter unless params
      map = Binding.match(params.copy(block:nil),@frame.node,expand_rest:true,positional_hash:true)
      throw :stop,map if Symbol===map
      map
    end

    def summarize(body,key,host,eigen,depth)
      if @frame && @frame.node.arguments
        map = bindings(body.parameters)
        nested = map.filter_map { |name,(kind,arg)| name if kind!=:default && Prism::CallNode===arg }
        unless nested.empty?
          reads = ResponseRoute.nodes(body).grep(Prism::LocalVariableReadNode).map(&:name)
          if (nested-reads).any?
            @needs << required_evidence
            events[@current] << :unused_input
          end
        end
      end
      super
    end

    def incoming(name,ctx)
      frame = @frame
      return super unless frame
      kind,arg = bindings(ctx.last.parameters)[name]
      arg = arg.value if Prism::ImplicitNode===arg
      return super unless kind!=:default && Prism::CallNode===arg
      @frame = frame.parent
      events[@current] << :demanded_input
      @needs.merge([required_evidence,:call_argument])
      snapshot = [@needs.dup,@sources.dup,@used.dup]
      terms = catch(:stop) { value(arg,frame.context) }
      return terms if Array===terms && !terms.empty? && terms.all? { |t| complete?(t) }
      @needs,@sources,@used = snapshot
      throw :stop,:opaque_dispatch if @demand || Requirements::REFLECTION.include?(arg.name) ||
        %i[send public_send __send__ new initialize].include?(arg.name)
      residual(arg,frame.context)
    ensure
      @frame = frame
    end
  end
end
