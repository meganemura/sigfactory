# frozen_string_literal: true

require_relative "uncertain_actuals"

module Chain
  # A mixed dispatch can have a fully verified destination on one arm.
  # The other arms never prove an entry. Keep a separate review for
  # whether the matching arm participates, plus the entry coverage fee.
  class DestinationPackets < UncertainActuals
    def apply(model,extra=[])
      @ground = model.replay([])
      super
    end

    def from_product(id,edges)
      return super if @model.seeds.key?(id)
      proof = @ground[id]
      throw :blocked,:unknown_source unless proof && !proof.types.empty? &&
        proof.types.all? { |t| String===t && Graph.exact?(t) }
      hosts = proof.types.flat_map { |t| known_hosts(t) }
      edges << Edge.new(:receiver_evidence,id,nil,nil,[:derived_receiver],nil)
      @trace << :derived_receiver
      hosts
    end

    def route(call,key,edges)
      state = super
      return state unless state==:mixed && !@uncertain.include?(call)
      # RoutedInputs checked every arm, including file and line on hits.
      @trace << :split_destination
      @evidence << :split_destination
      token = [method_id(key),"matching_arm",method_id(@contexts.fetch(call)),call.location.start_offset]
      edges << Edge.new(:gate,"dispatch:"+JSON.generate(token),nil,nil,[],nil)
      :here
    end


    def used_route? = @trace.intersect?(%i[derived_receiver split_destination])
  end
end
