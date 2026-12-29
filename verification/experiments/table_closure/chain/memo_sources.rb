# frozen_string_literal: true

require_relative "memo_limits"

module Chain
  class MemoSources < MemoLimits
    def candidates(graph, groups, modules, extend_contracts: false)
      fields = groups.values.flat_map(&:keys).to_set
      sources = {}
      defs.each do |key, nodes|
        next if key[1] || !nodes.one?
        body = nodes.first
        parts = ResponseRoute.nodes(body)
        next if parts.any? { |n| n != body && %i[def_node class_node module_node singleton_class_node block_node lambda_node].include?(n.type) }
        next if parts.grep(Prism::CallNode).any? { Requirements::REFLECTION.include?(_1.name) }
        parts.grep(Prism::InstanceVariableOrWriteNode).each do |write|
          id = field(key,write.name)
          next unless fields.include?(id)
          call = write.value
          next unless call.is_a?(Prism::CallNode) && !call.safe_navigation? && !call.attribute_write? && !call.block
          dest = origin(call,key)
          next unless dest && dest.last != "initialize"
          source = if defs.key?(dest)
                     method_id(dest) if defs.fetch(dest).one?
                   else
                     _, owner, info = FieldLookup.first(modules,dest)
                     "external:" + JSON.generate([owner,nil]) if owner && info[2] == owner.last
                   end
          next unless source
          if extend_contracts && source.start_with?("external:") && !graph.rows.key?(source)
            graph.add(source, :contract, stop: :outside)
          end
          sources[id] = source if graph.rows.key?(source)
        end
      end
      sources
    end

    def self.gather(root, project, extend_contracts: false)
      modules = JSON.parse(File.read(File.join(project, ".sigfactory/cache/lookup-5.json"))).fetch("modules")
      extract(root, project) do |scan, graph, missing, ids, extra, demands|
        linked = scan.link(graph)
        raw = InputCut.project(linked, ids, extra, demands)
        groups = scan.classify(raw)
        sources = scan.candidates(linked,groups,modules, extend_contracts: extend_contracts)
        extra = extra | linked.rows.keys.grep(/^external:/) if extend_contracts
        plans = groups.filter_map do |id, fields|
          next unless fields.keys.all? { sources.key?(_1) }
          [id, sources.slice(*fields.keys)]
        end.to_h
        yield scan, raw, linked, demands if block_given?
        [raw, plans, linked, ids, extra, demands, missing]
      end
    end

    def self.connect(data,runs)
      data.zip(runs).map do |(g, ids, extra, fees, missing,_),run|
        copy = Graph.new
        copy.rows.merge!(g.rows)
        checks = fees.dup
        run[1].each do |id, fields|
          next unless fields.values.all? { g.rows.key?(_1) }
          copy.rows[id] = g.rows.fetch(id).reject { %i[complex_store memoization].include?(_1.stop) }
          fields.each do |field, source|
            token = "review:memo:" + field
            copy.add(token,:review,stop: :outside) if checks.add?(token)
            copy.add(id,:gate,source: token)
            copy.add(id,:memo, source: source, requires: %i[all_stores field_identity after_initialization dispatch normal_result])
          end
        end
        [copy,ids,extra,checks,missing,run.first.rows.keys.filter_map do |id|
          kinds = copy.rows.fetch(id).filter_map(&:stop).uniq
          [id, kinds.one? ? kinds.first : :multiple] unless kinds.empty?
        end.to_h]
      end
    end
  end
end

if $PROGRAM_NAME == __FILE__
  pairs = ARGV.each_slice(2).to_a
  [false,true].each do |extend_contracts|
    runs = pairs.map { Chain::MemoSources.gather(*_1, extend_contracts: extend_contracts) }
    p extended: extend_contracts, targets: runs.sum { _1[1].size }, fields: runs.sum { _1[1].values.reduce({},:merge).size }
    data = Chain::MemoSources.connect(Chain::PaidLimits.prepare(runs),runs)
    Chain::PaidLimits.report(data, { linked: Chain::PaidLimits.measure(data,nil) }, pairs.map(&:last))
  end
end
