# frozen_string_literal: true

require_relative "base_fields"
require_relative "premise_loss"

module Chain
  class PaidFields < BaseFields
    def self.dependencies(model, graph, paid, id)
      queue = [id]
      seen = Set[id]
      queue.each do |key|
        model.inputs.fetch(key).each { |dep| queue << dep if !paid.include?(dep) && seen.add?(dep) }
      end
      queue.flat_map do |key|
        graph.rows.fetch(key).select { |edge| edge.requires.include?(:after_initialization) }.flat_map do |edge|
          [key,edge.source].grep(/^v:/)
        end
      end.uniq
    end

    def self.report(data,pairs)
      chosen = nil
      base,following, = PaidLimits.measure(data,nil) { |keys| chosen = keys }
      groups = Hash.new { |h,k| h[k] = Set.new }
      data.each_with_index do |(graph,*),i|
        paid = chosen.filter_map { |j,key| key if i == j }.to_set
        cuts = PremiseLoss.losses(graph,paid)
        model = Minimum.new(graph)
        scan = new
        scan.scan(Prism.parse(Input.read(pairs[i].first)).value)
        (cuts.fetch(:after_initialization) - cuts.fetch(:base_init_only)).each do |id|
          next unless following.include?([i,id])
          fields = dependencies(model,graph,paid,id)
          states = fields.map { |field| scan.classify(field) }.uniq.sort_by(&:to_s)
          category = if states.include?([false,:early]) then :early_without_init
                     elsif states.include?([false,:uncertain]) then :uncertain
                     elsif states.include?([true,:early]) then :early_with_init
                     elsif states.empty? then :no_field_row
                     elsif states.any? { |_,state| state == :after } then :after
                     else :none end
          groups[category] << [i,id]
        end
      end
      masks = CohortCurve.masks(base | following,pairs.map(&:last))
      groups.each { |group,ids| p [group,CohortCurve.counts(ids,masks)] }
    end
  end
end

if $PROGRAM_NAME == __FILE__
  pairs = ARGV.each_slice(2).to_a
  runs = pairs.map { Chain::MemoSources.gather(*_1,extend_contracts: true) }
  Chain::PaidFields.report(Chain::MemoSources.connect(Chain::PaidLimits.prepare(runs),runs),pairs)
end
