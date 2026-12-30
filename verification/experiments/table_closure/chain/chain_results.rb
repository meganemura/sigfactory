# frozen_string_literal: true

require_relative "argument_results"

module Chain
  class ChainResults < ArgumentResults
    def eligible?(id)
      super
      @targets.fetch(id,[]).any? do |_,body,_|
        ResponseRoute.nodes(body).any? { |n| Prism::CallNode===n && Prism::CallNode===n.receiver }
      end
    end

    def required_evidence = :chained_dispatch

    def receiver_terms(node,ctx)
      previous = @demand
      @demand = node
      terms = super.flat_map do |term|
        next [term] unless Slot===term
        type = @model.seeds[term.id]
        throw :stop,:opaque_receiver unless type
        @sources << term.id
        events[@current] << :slot_seed
        heads(type)
      end
      throw :stop,:empty_receiver if terms.empty?
      if Prism::CallNode===node
        events[@current] << :resolved
        @needs << :chained_dispatch
      end
      terms
    ensure
      @demand = previous
    end

    def opaque_source?(id)
      return false if @demand && id.start_with?("m:")
      super
    end

    # Erasure is local to a receiver. The outer call must still prove
    # its result from the active implementation on every runtime host.
    def heads(type)
      parsed = RBS::Parser.parse_type(type,require_eof:true)
      names = @pins.dispatch_members(parsed).uniq
      throw :stop,:unknown_arm unless !names.empty? && names.all? { |n| Graph.exact?(n) || %w[::Array ::Hash ::Set ::Proc].include?(n) }
      names
    rescue RBS::ParsingError
      throw :stop,:invalid_type
    end

    def invoke(host,eigen,node,depth)
      intermediate = node.equal?(@demand)
      events[@current] << :attempt if intermediate
      owner,side,info = lookup(host,eigen,node.name.to_s)
      if Array===info && intermediate && info[2]==node.name.to_s && info.first.to_s.start_with?("/runbox/app/app/")
        key = ["::#{owner}",side,info[2]]
        id = method_id(key)
        found = @targets.fetch(id,[])
        if @model.seeds.key?(id) && found.one? && found[0][2]==info.first && found[0][1].location.start_line==info[1]
          throw :stop,:dynamic if node.name==:method_missing || Requirements::REFLECTION.include?(node.name)
          @sources << id
          @needs << :fixed_definitions
          events[@current] << :seed
          return heads(@model.seeds.fetch(id))
        end
      end
      if info==0 && !node.arguments && !node.block && node.name!=:new &&
          node.name!=:method_missing && !Requirements::REFLECTION.include?(node.name)
        result = @pins.resolve(owner,side,node.name.to_s,0,receiver:eigen ? nil : "::#{host}",
          intermediate:intermediate ? :dispatch : false)
        if result
          types,sigs = result
          throw :stop,:unknown_arm if types.empty? || types.any? { |t| !Graph.exact?(t) && !(intermediate && %w[::Array ::Hash ::Set ::Proc].include?(t)) }
          @used.merge(sigs)
          @needs.merge(%i[rbs fixed_definitions])
          events[@current] << :contract
          return types.to_a
        end
      end
      super
    end
  end
end
