# frozen_string_literal: true

require_relative "split_exits"

module Chain
  class ChainProviders < ActiveBodies::Returns
    include OrderedSlice::Reads
    include PricedProvider

    def required_evidence = :chain_provider
    def provider_evidence = required_evidence
    def intermediate_contract(host,eigen,node,owner,side,info)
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
      options = {receiver:eigen ? nil : "::#{host}",keywords:keys,intermediate: :dispatch}
      events[@current] << :contract_attempt
      result = if info==0
                 @pins.resolve(owner,side,node.name.to_s,args.size,**options)
               else
                 @pins.gem_contract(info.first,owner,side,node.name.to_s,actual:Array.new(args.size),**options)
               end
      return unless Array===result
      types,sigs = result
      return unless !types.empty? && types.all? { |t| Graph.exact?(t) || %w[::Array ::Hash ::Set ::Proc].include?(t) }
      @used.merge(sigs)
      @needs.merge(%i[fixed_definitions chain_provider rbs])
      events[@current] << :intermediate_contract
      types.to_a
    end


    def apply(model)
      @ground = model.replay([])
      super
    end

    def receiver_proof(id) = @ground[id]

    def retain_receiver(id,proof)
      @sources << id
    end

    def invoke(host,eigen,node,depth)
      if @demand.equal?(node) && !node.block && !node.attribute_write? &&
         !Requirements::REFLECTION.include?(node.name) && node.name!=:method_missing
        owner,side,info = lookup(host,eigen,node.name.to_s)
        contract = intermediate_contract(host,eigen,node,owner,side,info)
        return contract if contract
        if Array===info && info[2]==node.name.to_s
          id = method_id(["::#{owner}",side,info[2]])
          rows = @targets.fetch(id,[])
          proof = receiver_proof(id)
          if proof && rows.one? && rows.first.last==info.first && rows.first[1].location.start_line==info[1] &&
              proof.types.all? { |t| String===t && Graph.exact?(t) }
            retain_receiver(id,proof)
            @needs.merge(%i[fixed_definitions chain_provider])
            events[@current] << :grounded
            return proof.types.to_a
          end
        end
      end
      return super if @demand || !(Prism::CallNode===node.receiver) ||
        node.block || node.attribute_write? || NONLOCAL.include?(node.name) ||
        Requirements::REFLECTION.include?(node.name) ||
        %i[send public_send __send__ method_missing new initialize].include?(node.name)
      events[@current] << :terminal_host
      snapshot = [@needs.dup,@sources.dup,@used.dup]
      terms = catch(:stop) { super }
      if Array===terms && !terms.empty? && terms.all? { |t| complete?(t) }
        @needs << :chain_provider
        return terms
      end
      @needs,@sources,@used = snapshot
      events[@current] << :provider_attempt
      @needs << :external_coverage
      bound(node,host,eigen)
    end
  end
end
