# frozen_string_literal: true

require_relative "product_origins"

module Chain
  class ProductExternal < ProductOrigins
    DIRECT = %i[external_call external_constructor].freeze
    attr_reader :failures, :batches

    # A generated reader is only a proposed contract. Require the agent
    # to supply that entire bound, including nil, before replaying a path.
    def shared_result(owner,eigen,call)
      result = super
      return result if !@external_phase || result || eigen || call.arguments || call.block || call.attribute_write?
      token = "external:" + JSON.generate([["::#{owner}",false,call.name.to_s],nil])
      bounds = @reader_checks&.fetch(token,nil)
      return unless bounds && @external.include?(token)
      @dependencies << token
      @needs << :paid_reader_bound
      bounds.to_set
    end

    def candidates(model,paths)
      model.targets.reject { |id| model.missing.include?(id) }.filter_map do |id|
        stops = model.graph.rows.fetch(id,[]).filter_map(&:stop)
        next if stops.empty?
        external = paths.fetch(id,[]).any? { |s| s && s.first.first&.start_with?("external:") }
        kinds = external ? DIRECT + ProductOpportunities::GROUPS[:call_chains] : DIRECT
        next unless (stops - kinds).empty?
        [id,(stops - DIRECT).empty? ? :direct : :chain]
      end.to_h
    end

    def apply_external(model,original,paths,index)
      pending = candidates(model,paths)
      @external_phase = true
      @failures,@batches = {},[]
      @barriers,@receiver_bounds,@proofs_used = {},{},{}
      copy = model.dup
      graph = Graph.new
      graph.rows.merge!(model.graph.rows)
      copy.instance_variable_set(:@graph,graph)
      copy.instance_variable_set(:@prices,model.prices.dup)
      copy.instance_variable_set(:@requirements,nil)
      @available = model.slots
      @external = model.prices.select { |_,v| v == :external }.keys.to_set
      @slices = {}
      loop do
        @reviews = copy.prices.select { |_,v| v == :review }.keys.to_set
        @known = OriginFlow.new(copy).known
        batch = {}
        pending.each do |id,kind|
          answer = if kind == :chain
                     rewrite(id,original.rows.fetch(id,[]),paths[id]) || @barriers[id]
                   else
                     catch(:blocked) { replacement(id,graph.rows.fetch(id),index[id]) }
                   end
          if Array === answer && !answer.empty? && answer.none?(&:stop)
            batch[id] = answer
            @failures.delete(id)
          else
            @failures[id] = [kind,answer.is_a?(Symbol) ? answer : :unknown]
          end
        end
        break if batch.empty?
        @batches << batch.keys.map { |id| pending.delete(id) }.tally
        batch.values.flatten(1).each do |e|
          next unless e.kind == :gate && e.source.start_with?("dispatch:")
          copy.prices[e.source] = :review
          graph.add(e.source,:review,stop: :outside) unless graph.rows.key?(e.source)
        end
        graph.rows.merge!(batch)
      end
      copy
    ensure
      @external_phase = false
    end
  end
end

if $PROGRAM_NAME == __FILE__
  abort "supply ROOT LOOKUP SNAPSHOT GEMS PRODUCT PREVIOUS for each app" unless ARGV.size == 24
  after = []
  before = Chain::ProductExternal.four(ARGV.each_slice(6).to_a) do |_,scan,_,model,paths,original,index|
    after << scan.apply_external(model,original,paths,index)
    p batches: scan.batches, failed: scan.failures.values.tally
  end
  old = Chain::ProductBaseline.measure(before)[1]
  witness = Chain::ProductBaseline.measure(after)
  p Chain::ProductBaseline.summary(after,witness: witness)
  p gained: (witness[1].keys-old.keys).size, lost: (old.keys-witness[1].keys).size,
    paid_readers: witness[1].values.count { |proof| proof.assumptions.include?(:paid_reader_bound) }
end
