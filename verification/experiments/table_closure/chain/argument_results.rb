# frozen_string_literal: true

require_relative "constant_results"
require_relative "binding"

module Chain
  # Frames retain the caller's environment, even for repeated uses of
  # the same AST in a recursive call. Evaluate only demanded operands.
  class ArgumentResults < ConstantResults
    Frame = Data.define(:node,:context,:parent)
    attr_reader :events

    def eligible?(id)
      @current = id
      @screening = false
      @events ||= {}
      @events[id] = []
      @targets.fetch(id,[]).any? do |_,body,_|
        ResponseRoute.nodes(body).any? { |n| Prism::CallNode===n && n.arguments }
      end
    end

    def required_evidence = :call_argument

    def send_result(node,ctx)
      previous = @caller
      @caller = ctx
      super
    ensure
      @caller = previous
    end

    def invoke(host,eigen,node,depth)
      previous = @frame
      @frame = Frame.new(node,@caller,previous)
      super
    ensure
      @frame = previous
    end

    def opaque_source?(id)
      return false if id.start_with?("m:") && @frame&.node&.arguments
      super
    end

    def incoming(name,ctx)
      frame = @frame
      return super unless frame
      params = ctx.last.parameters
      throw :stop,:missing_parameter unless params
      mapping = Binding.match(params.copy(block:nil),frame.node,expand_rest:true,positional_hash:true)
      throw :stop,mapping if Symbol===mapping
      kind,expr = mapping[name]
      throw :stop,:unbound unless expr
      @events.fetch(@current) << kind
      @needs << :call_argument
      if kind==:default
        # Parameter defaults have their own evaluation order.
        throw :stop,:complex_default unless LITERALS.key?(expr.type)
        return [LITERALS.fetch(expr.type)]
      end
      @frame = frame.parent
      value(expr,frame.context)
    ensure
      @frame = frame
    end
  end
end
