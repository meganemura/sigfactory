# frozen_string_literal: true

require_relative "macro_sources"
require_relative "operand_contracts"
require_relative "ordered_slice"

module Chain
  module JointCalls
    # Evaluate all operands and all alternatives in the same lexical frame.
    # Only the declaration registry is shared between scans.
    module Frame
      include OrderedSlice::Reads
      include GeneratedReceivers::Intermediate
      include OperandContracts::Transfer
      include MacroSources

      def invoke(host,eigen,node,depth)
        events[@current] << :joint_dispatch
        @needs << :joint_dispatch
        super
      end
    end

    class Returns < ActiveBodies::Returns
      include Frame
      def required_evidence = :joint_dispatch
    end

    class Fields < WriterPackets
      include ActiveBodies
      include Frame
      def collect(id)
        throw :stop,:outside unless cohort.include?(id)
        result = super
        throw :stop,:unused unless @needs.include?(:joint_dispatch)
        result
      end
    end

    class Inputs < GeneratedReceivers::Inputs
      include OrderedSlice::InputReads
      attr_accessor :cohort
      def screened?(id) = cohort.include?(id)
    end
  end
end
