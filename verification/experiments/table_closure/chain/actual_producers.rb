# frozen_string_literal: true

require_relative "actual_origins"
require_relative "field_lookup"

module Chain
  class ActualProducers < ActualOrigins
    def producer(expr,owner,modules,graph)
      return unless owner && !expr.safe_navigation? && !expr.attribute_write? && !expr.block
      return unless !expr.receiver || expr.receiver.is_a?(Prism::SelfNode)
      _,dest,info = FieldLookup.first(modules,[*owner.take(2),expr.name.to_s])
      return unless dest && info[2] == expr.name.to_s && info[1].is_a?(Integer)
      id = if defs.fetch(dest,[]).one?
             method_id(dest)
           elsif !defs.key?(dest)
             "external:" + JSON.generate([dest,nil])
           end
      id if id && graph.rows.key?(id)
    end

    def plans(graph,modules)
      owners = {}
      defs.each do |key,nodes|
        next unless nodes.one?
        parts = ResponseRoute.nodes(nodes.first)
        next if parts.any? { |n| n != nodes.first && %i[def_node class_node module_node singleton_class_node block_node lambda_node].include?(n.type) }
        parts.grep(Prism::CallNode).each { |call| owners[call] = key }
      end
      values = Hash.new { |h,k| h[k] = Set.new }
      rows = candidates(graph) { |id,expr| values[id] << expr }
      rows.filter_map do |id,(kind,checks)|
        next unless kind == :send
        sources = values.fetch(id).map { |expr| producer(expr,owners[expr],modules,graph) }
        gates = checks.dup
        values.fetch(id).each { |expr| gates << "review:value:#{expr.location.start_offset}:#{expr.location.end_offset}" }
        [id,[gates,sources]]
      end.to_h
    end

    def self.groups(root,project,row)
      scan = new
      scan.scan(Prism.parse(Input.read(root)).value)
      modules = JSON.parse(File.read(File.join(project,".sigfactory/cache/lookup-5.json"))).fetch("modules")
      scan.plans(row.first,modules)
    end

    def self.trials(data,groups)
      valid = groups.map { |g| g.reject { |_,(_,sources)| sources.include?(nil) } }
      p [groups.sum(&:size),valid.sum(&:size)]
      checked = ActualReviews.review(data,groups.map { |g| g.transform_values(&:first) })
      linked = ActualReviews.review(data,valid.map { |g| g.transform_values(&:first) })
      linked.zip(valid).each do |(graph,*),rows|
        rows.each do |id,(_,sources)|
          sources.uniq.each { |source| graph.add(id,:actual,source: source,requires: %i[dispatch all_calls normal_result]) }
        end
      end
      { checked: PaidLimits.measure(checked,nil), linked: PaidLimits.measure(linked,nil) }
    end
  end
end

if $PROGRAM_NAME == __FILE__
  pairs = ARGV.each_slice(2).to_a
  runs = pairs.map { Chain::MemoSources.gather(*_1, extend_contracts: true) }
  data = Chain::MemoSources.connect(Chain::PaidLimits.prepare(runs),runs)
  groups = pairs.map.with_index { |pair,i| Chain::ActualProducers.groups(*pair,data[i]) }
  Chain::PaidLimits.report(data, Chain::ActualProducers.trials(data,groups), pairs.map(&:last))
end
