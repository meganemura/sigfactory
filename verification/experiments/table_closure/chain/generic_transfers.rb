# frozen_string_literal: true

require_relative "product_method_types"
require_relative "chain_providers"

module Chain
  class GenericTransfers < ChainProviders
    include FormalPairs
    def provider_evidence = :chain_provider
    def required_evidence = :generic_transfer
    # Only the immediate dispatch may consume an erased container.
    def container_head(type,host,eigen)
      case type
      when RBS::Types::Tuple then "::Array"
      when RBS::Types::ClassInstance
        type.name.to_s if %w[::Array ::Hash ::Set].include?(type.name.to_s)
      when RBS::Types::Bases::Instance
        "::#{host}" if eigen && %w[Array Hash Set].include?(host)
      end
    end


    def expand_result(type,bindings)
      case type
      when RBS::Types::Optional then expand_result(type.type,bindings)+["nil"]
      when RBS::Types::Union then type.types.flat_map { |arm| expand_result(arm,bindings) }
      when RBS::Types::Variable then bindings.fetch(type.name) { throw :stop,:unbound }
      else
        throw :stop,:result_shape unless Graph.exact?(type.to_s)
        [type.to_s]
      end
    end

    def substitute(sig,args,kw,params,ctx)
      vars = sig.type_params.map(&:name)
      throw :stop,:bounds if sig.type_params.any? { |p| p.upper_bound || p.lower_bound || p.default_type }
      throw :stop,:shadow unless (vars & params).empty?
      result = sig.type.return_type
      needed = result.free_variables
      throw :stop,:receiver_variable unless needed.subset?(vars.to_set)
      bindings = {}
      pairs(sig.type,args,kw).each do |formal,expr|
        throw :stop,:shape unless formal
        t = formal.type
        next unless t.free_variables.intersect?(needed)
        throw :stop,:nested_variable unless RBS::Types::Variable===t
        values = value(Prism::ImplicitNode===expr ? expr.value : expr,ctx)
        throw :stop,:incomplete if values.empty? || !values.all? { |term| complete?(term) }
        events[@current] << :symbolic if values.any? { |v| Slot===v }
        (bindings[t.name] ||= []).concat(values)
      end
      expand_result(result,bindings)
    end

    def invoke(host,eigen,node,depth)
      return super unless node.arguments && !node.block && !node.attribute_write? && @caller &&
        !Requirements::REFLECTION.include?(node.name) && node.name!=:method_missing
      name = node.name.to_s
      owner,side,info = lookup(host,eigen,name)
      return super unless info==0 || (Array===info && info[2]==name && info.first.to_s.start_with?("/runbox/gems/"))
      events[@current] << :library
      args = node.arguments.arguments.dup
      kw = {}
      if Prism::KeywordHashNode===args.last
        args.pop.elements.each do |p|
          return super unless Prism::AssocNode===p && Prism::SymbolNode===p.key
          key = p.key.unescaped.to_sym
          return super if kw.key?(key)
          kw[key] = p.value
        end
      end
      return super if args.any? { |a| %i[splat_node forwarding_arguments_node keyword_hash_node].include?(a.type) }
      inputs = [owner,side,name,args.size,kw.keys]
      events[@current] << :signature_lookup
      found = if info==0
                @pins.argument_signatures(*inputs)
              else
                @pins.gem_contract(info.first,owner,side,name) { |bundle| bundle.argument_signatures(*inputs) }
              end
      return super unless Array===found
      events[@current] << :generic
      matches,implicit,params = found
      if @demand.equal?(node)
        heads = matches.map { |sig| container_head(sig.type.return_type,host,eigen) }
        if heads.none?(&:nil?)
          heads << "nil" if matches.any? { |sig| implicit.include?(sig) }
          @used.merge(matches.map { |sig| [owner,side,name,sig.to_s] })
          @needs.merge(%i[generic_transfer fixed_definitions rbs])
          events[@current] << :dispatch_only
          return heads.uniq
        end
      end
      result = matches.flat_map do |sig|
        terms = substitute(sig,args,kw,params,@caller)
        @used << [owner,side,name,sig.to_s]
        implicit.include?(sig) ? terms+["nil"] : terms
      end
      @needs.merge(%i[generic_transfer fixed_definitions rbs])
      events[@current] << :substituted
      result.uniq
    end
  end
end
