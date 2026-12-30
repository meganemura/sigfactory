# frozen_string_literal: true

require_relative "iteration_inputs"

module Chain
  # Keep unresolved destinations as possible contributors. Neither this
  # widening nor its fee is evidence that a call reaches the definition.
  class UncertainActuals < IterationInputs
    UNKNOWN = %i[constant producer unknown_arm unknown_source field_context flow
      unresolved no_host receiver unobserved].freeze

    def build_packet(key,params)
      packet = super
      return packet unless packet.sites.any? { |state,_,_| state==:here }
      sites = packet.sites.map.with_index do |(state,call,mapping),index|
        next [state,call,mapping] unless UNKNOWN.include?(state) && Prism::CallNode===call
        next [state,call,mapping] unless call.name.to_s==key.last
        next [state,call,mapping] if call.attribute_write? || call.safe_navigation? ||
          Requirements::REFLECTION.include?(call.name) || call.name==:method_missing
        @trace << :possible_route
        @evidence << :uncertain_actual
        token = [method_id(key),"possible_route",index]
        packet.edges << Edge.new(:gate,"dispatch:"+JSON.generate(token),nil,nil,[],nil)
        [:mixed,call,columns(params,call)]
      end
      packet.with(sites:sites)
    end

    def used_route? = @evidence.include?(:uncertain_actual)

    def collect(id)
      edges = super
      throw :blocked,:unused unless used_route?
      edges
    end
  end
end
