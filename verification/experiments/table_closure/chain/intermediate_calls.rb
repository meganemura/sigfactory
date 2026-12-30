# frozen_string_literal: true

require_relative "complete_exits"

module Chain
  class IntermediateCalls < CompleteExits
    attr_reader :intermediate_checks

    def receiver_values(node)
      needs,signatures = @needs.dup,@signatures.dup
      result = catch(:unknown) { super }
      return result if result
      @needs,@signatures = needs,signatures
      while Prism::LocalVariableReadNode === node
        write = @locals[node.name]
        throw :unknown unless node.depth.zero? && write && write.location.end_offset <= node.location.start_offset
        node = write.value
      end
      throw :unknown unless @rbs && Prism::CallNode === node && node.receiver &&
        !node.safe_navigation? && !node.attribute_write? && !node.block &&
        !%i[method_missing send public_send __send__ eval initialize].include?(node.name)
      checks = (@intermediate_checks ||= {})
      offset = node.location.start_offset
      checks[offset] = :receiver
      types = receiver_values(node.receiver)
      throw :unknown if types.empty?
      types = (types - ["bool"]) | ["true","false"] if types.include?("bool")
      args,keys = contract_arguments(node)
      throw :unknown unless args
      actual = args.map { |arg| LITERALS[arg.type] }
      result = Set.new
      types.each do |type|
        checks[offset] = :lookup
        name = type.delete_prefix("singleton(").delete_suffix(")").delete_prefix("::")
        name = {"nil"=>"NilClass","true"=>"TrueClass","false"=>"FalseClass"}.fetch(name,name)
        owner,eigen,info = lookup(name,type.start_with?("singleton("),node.name.to_s)
        answer = if info == 0
                   checks[offset] = :core
                   @rbs.resolve(owner,eigen,node.name.to_s,args.size,actual,receiver: type,keywords: keys,intermediate: true)
                 elsif Array === info && info[2] == node.name.to_s && info.first.to_s.start_with?("/runbox/gems/")
                   checks[offset] = :gem
                   @rbs.gem_contract(info.first,owner,eigen,info[2],actual: actual,receiver: type,keywords: keys,intermediate: true)
                 end
        throw :unknown unless Array === answer
        result.merge(answer.first)
        @signatures |= answer.last
      end
      throw :unknown unless result.intersect?(Set["::Array","::Hash"])
      checks[offset] = :resolved
      @needs.merge(%i[fixed_definitions rbs])
      result
    end
  end
end
