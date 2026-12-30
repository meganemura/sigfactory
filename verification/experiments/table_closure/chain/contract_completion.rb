# frozen_string_literal: true

require_relative "block_completion"

module Chain
  class ContractCompletion < BlockCompletion
    def required_evidence = :contract_completion

    def completion_evidence = :terminal_chain
    def intermediate_head?(type) = %w[::Array ::Hash ::Set ::Proc].include?(type)

    def proof(id)
      terms = super
      throw :stop,:no_chain unless @needs.include?(completion_evidence)
      terms
    end

    # A container head is sufficient only for lookup. At the last call
    # require a complete result from every compatible overload.
    def contract_terms(host,eigen,node,intermediate)
      owner,side,info = lookup(host,eigen,node.name.to_s)
      return unless owner && (info==0 || (Array===info && info[2]==node.name.to_s &&
        info.first.to_s.start_with?("/runbox/gems/")))
      args = (node.arguments&.arguments || []).dup
      keys = []
      if Prism::KeywordHashNode===args.last
        args.pop.elements.each do |pair|
          return unless Prism::AssocNode===pair && Prism::SymbolNode===pair.key
          keys << pair.key.unescaped.to_sym
        end
      end
      return unless keys.uniq.size==keys.size
      return if args.any? { |a| Prism::SplatNode===a || Prism::ForwardingArgumentsNode===a }
      options = {receiver:eigen ? nil : "::#{host}",keywords:keys,block:!!node.block,
        intermediate:intermediate ? :dispatch : false}
      events[@current] << (intermediate ? :inner_attempt : :outer_attempt)
      resolve = ->(pins) { pins.resolve(owner,side,node.name.to_s,args.size,**options) }
      result = info==0 ? resolve.call(@pins) : @pins.gem_contract(info.first,owner,side,node.name.to_s,&resolve)
      return unless Array===result
      types,sigs = result
      return if types.empty? || types.any? { |t| !Graph.exact?(t) && !(intermediate && intermediate_head?(t)) }
      @needs.merge(%i[rbs fixed_definitions])
      @used.merge(sigs)
      events[@current] << (intermediate ? :inner_contract : :outer_contract)
      types.to_a
    end

    def invoke(host,eigen,node,depth)
      inner = @demand.equal?(node)
      outer = !@demand && depth.zero? && Prism::CallNode===node.receiver
      return super unless inner || outer
      throw :stop,:dynamic if node.attribute_write? || NONLOCAL.include?(node.name) ||
        Requirements::REFLECTION.include?(node.name) || %i[send public_send __send__ method_missing initialize].include?(node.name)
      @needs.merge([required_evidence,:terminal_chain]) if outer
      unless node.name==:new
        terms = contract_terms(host,eigen,node,inner)
        return terms if terms
      end
      return super unless outer && !node.block && node.name!=:new
      snapshot = [@needs.dup,@sources.dup,@used.dup]
      terms = catch(:stop) { super }
      return terms if Array===terms && !terms.empty? && terms.all? { |t| complete?(t) }
      @needs,@sources,@used = snapshot
      terms = bound(node,host,eigen)
      @needs << :universal_return
      @needs << :external_coverage if terms.any? { |t| t.id.start_with?("external:") }
      terms
    end
  end
end
