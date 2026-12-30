# frozen_string_literal: true

require_relative "explicit_reviews"

module Chain
  class AliasReviews < ExplicitReviews
    def receiver_allowed?(call) = Prism::LocalVariableReadNode===call.receiver
    def review_evidence = super + %i[ordered_slice alias_review]

    def verify_call(key,d,path,call,edge,eigen:false)
      flow = @flows[d] ||= OrderedSlice.analyze(d)
      origins = flow&.values&.fetch(call.receiver,nil)
      return :missing_alias unless origins && !origins.empty?
      origins.each do |origin|
        return :unknown_alias unless Prism::Node===origin
        rewritten = call.copy(receiver:origin)
        if Prism::SelfNode===origin
          state = TailReviews.instance_method(:verify_call).bind_call(self,key,d,path,rewritten,edge,eigen:eigen)
        elsif (type = LITERALS[origin.type]) && type.start_with?("::")
          owner = key.first.delete_prefix("::")
          return :caller unless lookup(owner,eigen,key.last)==[owner,eigen,[path,d.location.start_line,key.last]]
          state = verify_destination(type.delete_prefix("::"),false,call.name.to_s,edge)
        else
          state = super(key,d,path,rewritten,edge,eigen:eigen)
        end
        return state unless state==:verified
      end
      :verified
    end
  end
end
