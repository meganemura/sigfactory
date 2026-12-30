# frozen_string_literal: true

require_relative "split_exits"
require_relative "provider_results"

module Chain
  # The paid implementation bound covers all normal completions,
  # including no yield and any number of next values. A break can
  # bypass that bound. A return bypasses the enclosing call entirely.
  class BlockCompletion < ActiveBodies::Returns
    include OrderedSlice::Reads
    include PricedProvider

    def apply(model)
      copy = super
      proposed = audit.filter_map do |id,terms|
        next unless Array===terms
        [id,terms.grep(Slot).map(&:id).grep(/^external:/).uniq]
      end.to_h
      active = ProviderResults.shared(proposed,model.prices)
      (proposed.keys-active.keys).each do |id|
        audit[id] = :single_use
        contracts.delete(id)
        copy.graph.rows[id] = model.graph.rows.fetch(id,[])
      end
      (copy.prices.keys-model.prices.keys-active.values.flatten).each do |id|
        copy.prices.delete(id)
        copy.graph.rows.delete(id)
      end
      copy
    end

    def required_evidence = :block_completion
    def provider_evidence = required_evidence

    def proof(id)
      terms = super
      throw :stop,:unused unless @needs.include?(required_evidence)
      terms
    end

    def summarize(body,key,host,eigen,depth)
      return super unless depth.zero?
      parts = ResponseRoute.nodes(body)
      throw :stop,:control if parts.any? { |n| n!=body && (ExitSlice::NEST+%i[redo_node retry_node ensure_node]).include?(n.type) }
      throw :stop,:reflection if parts.grep(Prism::CallNode).any? { |c| Requirements::REFLECTION.include?(c.name) }
      throw :stop,:parameter_return if body.parameters && ResponseRoute.nodes(body.parameters).any? { |n| Prism::ReturnNode===n }
      @escapes = parts.grep(Prism::BlockNode).flat_map { |b| direct_parts(b).grep(Prism::ReturnNode) }.to_set
      ctx = [key,host,eigen,depth,body]
      jumps = @escapes.flat_map { |r| scalar_jump(r) }
      unless jumps.empty?
        events[@current] << :method_escape
        @needs << required_evidence
      end
      paths = walk(body.body,ctx)
      (jumps+(paths.returns+paths.tails).uniq.flat_map { |n| value(n,ctx) }).uniq
    end

    def plain(node,ctx)
      return super unless node && ctx[3].zero?
      returns = ResponseRoute.nodes(node).grep(Prism::ReturnNode)
      return super if returns.empty? || !returns.all? { |r| @escapes.include?(r) }
      Paths.new([],[node])
    end

    def invoke(host,eigen,node,depth)
      return super unless Prism::BlockNode===node.block
      throw :stop,:block_receiver if @demand || !depth.zero?
      throw :stop,:dynamic if node.attribute_write? || NONLOCAL.include?(node.name) ||
        Requirements::REFLECTION.include?(node.name) ||
        %i[send public_send __send__ method_missing new initialize].include?(node.name)
      events[@current] << :normal_attempt
      terms = bound(node,host,eigen)
      @needs << :universal_return
      @needs << :external_coverage if terms.any? { |t| t.id.start_with?("external:") }
      events[@current] << :normal_bound
      terms
    end
  end
end
