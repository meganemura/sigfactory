# frozen_string_literal: true

require_relative "chain_results"

module Chain
  class FeedbackResults < ChainResults
    attr_reader :rounds,:excluded,:attempts

    # Also sanitize previously serialized models. Keep targets fixed.
    def self.sanitize(model)
      rejected = model.seeds.select { |_,v| ProductBaseline.detached?(v) }.keys
      graph = Graph.new
      graph.rows.merge!(model.graph.rows)
      rejected.each do |id|
        graph.rows[id] = []
        graph.add(id,:outside,stop: :unbound_type)
      end
      copy = model.dup
      copy.instance_variable_set(:@seeds,model.seeds.except(*rejected))
      copy.instance_variable_set(:@status,model.status.merge(rejected.select { |id| model.slots.include?(id) }.to_h { |id| [id,:excluded] }))
      copy.instance_variable_set(:@graph,graph)
      copy.instance_variable_set(:@requirements,nil)
      copy
    end

    def eligible?(id)
      super
      @attempts[id] = []
      true
    end

    def required_evidence = :derived_receiver

    def apply(model,paid)
      current = self.class.sanitize(model)
      @rounds,@attempts = [],{}
      seen = Set.new
      loop do
        @receivers = {}
        @excluded = Hash.new(0)
        current.replay(paid).each do |id,proof|
          if proof.types.any?(Array)
            @excluded[:symbolic] += 1
            next
          end
          unless proof.decisions.all? { |k| current.prices[k]==:review } &&
              proof.products.all? { |k| current.seeds.key?(k) }
            @excluded[:unverified] += 1
            next
          end
          names = catch(:stop) { proof.types.flat_map { |type| heads(type) }.uniq }
          if Array===names && !names.empty?
            @receivers[id] = [names,proof]
          else
            @excluded[:unknown_arm] += 1
          end
        end
        break if !@rounds.empty? && @receivers.keys.to_set.subset?(seen)
        seen.merge(@receivers.keys)
        @rounds << @receivers.size
        current = super(current)
      end
      current
    end

    def reuse(id)
      names,proof = @receivers.fetch(id)
      @attempts.fetch(@current) << id
      # Flatten the original proof. Paying for id later cannot
      # substitute a symbolic variable for its earlier receiver proof.
      @sources.merge(proof.products).merge(proof.decisions)
      @needs.merge(proof.assumptions) << :derived_receiver
      names
    end

    def product(id)
      return reuse(id) if @demand && @receivers.key?(id)
      super
    end

    def invoke(host,eigen,node,depth)
      if node.equal?(@demand) && !node.block && !Requirements::REFLECTION.include?(node.name) && node.name!=:method_missing
        owner,side,info = lookup(host,eigen,node.name.to_s)
        if Array===info && info[2]==node.name.to_s
          id = method_id(["::#{owner}",side,info[2]])
          hits = @targets.fetch(id,[])
          if @receivers.key?(id) && hits.one? && hits.first[2]==info.first && hits.first[1].location.start_line==info[1]
            @needs << :fixed_definitions
            return reuse(id)
          end
        end
      end
      super
    end
  end
end
