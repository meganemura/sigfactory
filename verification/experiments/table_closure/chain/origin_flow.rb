# frozen_string_literal: true

require_relative "product_baseline"

module Chain
  # Compute the least union of value sources and propagate uncertainty
  # independently. A cycle with no initial value must poison its clients
  # even when another arm has an ordinary literal.
  class OriginFlow
    State = Data.define(:values,:unknown,:products,:fees,:conditions) do
      def initialize
        super(values: Set.new,unknown: Set.new,products: Set.new,fees: Set.new,conditions: Set.new)
      end

      def merge(other,value)
        before = size
        values.merge(other.values) if value
        unknown.merge(other.unknown)
        products.merge(other.products)
        fees.merge(other.fees)
        conditions.merge(other.conditions)
        size != before
      end

      def size = values.size + unknown.size + products.size + fees.size + conditions.size
      def known? = unknown.empty? && !values.empty?

      def proof
        ProductBaseline::Proof.new(values,fees,conditions,products) if known?
      end
    end

    attr_reader :states

    def initialize(model)
      @states = model.graph.rows.keys.to_h { |k| [k,State.new] }
      @uses = Hash.new { |h,k| h[k] = [] }
      @reviews = model.prices.select { |_,v| v == :review }.keys.to_set
      model.graph.rows.each do |id,edges|
        dest = states.fetch(id)
        if @reviews.include?(id)
          dest.fees << id
          next
        end
        dest.unknown << :empty if edges.empty?
        edges.each do |edge|
          dest.conditions.merge(edge.requires)
          if edge.stop || edge.message || edge.requires.include?(:free_result)
            dest.unknown << (edge.stop || :unverified_result)
          elsif edge.literal
            if edge.kind == :product && model.seeds[id] == edge.literal
              dest.products << id
              dest.values << edge.literal
            elsif Graph.exact?(edge.literal.to_s) && String === edge.literal
              dest.values << edge.literal
            else
              dest.unknown << :unusable
            end
          elsif !states.key?(edge.source)
            dest.unknown << :missing
          elsif @reviews.include?(edge.source) && !%i[gate receiver_evidence].include?(edge.kind)
            dest.unknown << :missing_value
          else
            @uses[edge.source] << [id,!%i[gate receiver_evidence].include?(edge.kind)]
          end
        end
      end
      propagate(states.keys)
      empty = states.keys.select { |k| states[k].values.empty? && !@reviews.include?(k) }
      empty.each { |k| states[k].unknown << :ungrounded if states[k].unknown.empty? }
      propagate(empty)
    end

    def propagate(keys)
      work = keys.dup
      queued = work.to_set
      until work.empty?
        id = work.pop
        queued.delete(id)
        @uses.fetch(id,[]).each do |dest,carry|
          if states[dest].merge(states[id],carry) && queued.add?(dest)
            work << dest
          end
        end
      end
    end

    def known = states.filter_map { |id,s| [id,s.proof] if s.known? }.to_h
  end
end
