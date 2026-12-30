# frozen_string_literal: true

require_relative "active_bodies"
require_relative "ordered_slice"
require_relative "keyword_results"

module Chain
  class ImplicitFrames < ActiveBodies::Returns
    include OrderedSlice::Reads
    include KeywordResults::Transfer
    def required_evidence = :implicit_frame

    def send_result(node,ctx)
      old_frame,old_caller = @frame,@caller
      return super if node.receiver || !node.arguments
      events[@current] << :implicit_send
      _,host,side,depth,body = ctx
      throw :stop,:rebound if ResponseRoute.nodes(body).grep(Prism::BlockNode).any? { |b| ResponseRoute.nodes(b).include?(node) }
      throw :stop,:dynamic if Requirements::REFLECTION.include?(node.name) || node.name==:method_missing
      entry = lookup(host,side,node.name.to_s)
      throw :stop,:implicit_lookup unless entry
      events[@current] << :implicit_target
      @needs.merge(%i[implicit_frame fixed_definitions])
      return super if node.block
      args = node.arguments.arguments
      @caller = ctx
      if args.any? { |arg| Prism::ForwardingArgumentsNode===arg }
        params = body.parameters&.compact_child_nodes || []
        throw :stop,:forward unless args.one? && params.one? && Prism::ForwardingParameterNode===params.first &&
          @frame && !@frame.node.block && @frame.node.arguments
        # Dispatch stays on this host. Operands belong to the frame
        # before the transparent relay, including reads of caller locals.
        args = @frame.node.arguments.arguments
        @caller,@frame = @frame.context,@frame.parent
        events[@current] << :relay
      end
      expanded = args.flat_map do |arg|
        next [arg] unless Prism::SplatNode===arg
        throw :stop,:coercion unless Prism::ArrayNode===arg.expression &&
          arg.expression.elements.none? { |el| Prism::SplatNode===el || Prism::KeywordHashNode===el }
        events[@current] << :literal_splat
        arg.expression.elements
      end
      throw :stop,:forward if expanded.any? { |arg| Prism::ForwardingArgumentsNode===arg }
      call = node.copy(arguments:expanded.empty? ? nil : node.arguments.copy(arguments:expanded))
      preserve_demand(call,node) { invoke(host,side,call,depth) }
    ensure
      @frame,@caller = old_frame,old_caller
    end
  end
end
