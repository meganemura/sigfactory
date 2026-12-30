# frozen_string_literal: true

require_relative "branch_completion"
require_relative "covered_writers"
require_relative "omission_packets"
require_relative "receiver_arms"

module Chain
  class PaidOrigins
    class Returns < BranchCompletion
      include ReceiverArms::Terms
      def walk(node,ctx)
        return super unless depth_zero_root?(node,ctx)
        @needs << :paid_origin
        ExceptionResults.instance_method(:walk).bind_call(self,node,ctx)
      end

      def depth_zero_root?(node,ctx) = ctx[3].zero? && node.equal?(ctx.last.body)
      def required_evidence = :paid_origin
      def completion_evidence = :paid_origin
    end

    class Fields < CoveredWriters
      include OrderedSlice::Reads
      include ReceiverArms::Terms
      attr_accessor :cohort
      def collect(id)
        throw :stop,:outside unless cohort.include?(id)
        @needs << :paid_origin
        super
      end
    end

    class Inputs < OmissionPackets
      include OrderedSlice::InputReads
      def skip_entry?(id) = !cohort.include?(id)
    end

    attr_reader :audit,:dependencies

    def initialize(table,late,root,pins)
      @returns = Returns.new(table,late).index(root,pins)
      @fields = Fields.new(table,late).index(root,pins)
      @inputs = Inputs.new(table,late).setup(Prism.parse(Input.read(root)).value,NominalCalls.locations(root),pins)
      @extras = ProductCallers.read(root).auxiliary_sites
    end

    # Walk backwards only to unpriced prerequisites. A paid source is
    # recorded but never supplies its own replacement.
    def self.trace(model,id,paid)
      queue = [id]
      seen = Set.new
      frontier = Set.new
      until queue.empty?
        key = queue.shift
        next unless seen.add?(key)
        edges = model.graph.rows.fetch(key,[])
        if edges.empty? || edges.any?(&:stop)
          frontier << key
          next
        end
        edges.filter_map(&:source).each do |source|
          if paid.include?(source) && source!=id
            frontier << source
          else
            queue << source
          end
        end
      end
      [seen,frontier]
    end

    def apply(model,paid)
      roots = paid.select { |id| model.prices.fetch(id)==:slot }.to_set
      open = roots.select { |id| model.requirements.fetch(id).empty? }.to_set
      [@returns,@fields,@inputs].each { |scan| scan.cohort = open }
      copy = @inputs.apply(@fields.apply(@returns.apply(model)),@extras)
      @dependencies = {}
      @audit = roots.to_h do |id|
        scan = {"m"=>@returns,"p"=>@inputs,"v"=>@fields}.fetch(id[0])
        state = open.include?(id) ? scan.audit.fetch(id,:missing) : :existing
        state = :linked if Array===state
        old = model.graph.rows.fetch(id,[]).select { |e| e.kind==:gate }
        raise "lost coverage" unless (old-copy.graph.rows.fetch(id,[])).empty?
        @dependencies[id] = self.class.trace(copy,id,paid)
        [id,state]
      end
      @replaceable = self.class.withdraw(copy,paid,roots)
      copy
    end

    attr_reader :replaceable

    def self.withdraw(model,paid,roots)
      roots.select do |id|
        proof = model.replay(paid.to_a-[id])[id]
        proof && !proof.decisions.include?(id)
      end.to_set
    end
  end
end
