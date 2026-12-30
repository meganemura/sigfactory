# frozen_string_literal: true

require_relative "receiver_arms"

module Chain
  module BoundaryInputs
    # An external decision describes every value entering the named
    # parameter or field. It cannot resolve a send or select an overload.
    module Sources
      include JointCalls::Frame
      include ReceiverArms::Terms

      def product(id)
        return super unless id.start_with?("p:","v:") && !@model.seeds.key?(id)
        case @model.status[id]
        when :absent,:interface,:excluded
          return super if @model.prices.key?(id)
          events[@current] << @model.status.fetch(id)
          id = "boundary:"+id
        when nil
          return super unless @model.prices[id]==:external || (!@model.graph.rows.key?(id) && !@model.prices.key?(id))
        else
          return super
        end
        throw :stop,:opaque_receiver if @demand
        @needs << :boundary_input
        events[@current] << :boundary_input
        [OpaqueResults::Slot.new(id)]
      end

      def apply(model)
        copy = super
        prices = copy.prices.dup
        @pending.each do |id|
          next if copy.graph.rows.key?(id)
          prices[id] = :external
          copy.graph.add(id,:outside,stop: :outside)
        end
        copy.instance_variable_set(:@prices,prices)
        copy.instance_variable_set(:@requirements,nil)
        copy
      end

      def index(root,pins)
        @pending = Set.new
        super
      end

      def link(graph,id,term)
        if OpaqueResults::Slot===term && !@model.slots.include?(term.id) && !@model.graph.rows.key?(term.id)
          @pending << term.id
        end
        super
      end
    end

    class Returns < ActiveBodies::Returns
      include Sources
      def required_evidence = :boundary_input
    end

    class Fields < WriterPackets
      include ActiveBodies
      include Sources
      def collect(id)
        throw :stop,:outside unless cohort.include?(id)
        result = super
        throw :stop,:unused unless @needs.include?(:boundary_input)
        result
      end
    end
  end
end
