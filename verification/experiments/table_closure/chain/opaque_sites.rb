# frozen_string_literal: true

require_relative "open_guard_causes"
require_relative "origin_sites"

module Chain
  class OpaqueSites < OriginSites
    def sites(wanted)
      found = wanted.to_h { |id| [id,Set.new] }
      add = lambda do |id,node|
        next unless found.key?(id) && node
        loc = node.location
        found[id] << [loc.start_offset,loc.end_offset]
      end
      expressions.each { |id,(_,expr)| add.call(id,expr) }
      calls = defs.values.flatten.flat_map { |body| ResponseRoute.nodes(body).grep(Prism::CallNode) }.group_by(&:name)
      defs.each do |key,nodes|
        next unless nodes.one? && (params = nodes.first.parameters)
        name = key.last == "initialize" && !key[1] ? :new : key.last.to_sym
        calls.fetch(name,[]).each do |call|
          matches = Binding.match(params,call)
          next unless matches.is_a?(Hash)
          matches.each { |param,(_,expr)| add.call(parameter_id(key,param),expr) }
        end
      end
      found
    end

    def self.partition(found)
      singles = found.select { |_,sites| sites.one? }
      buckets = singles.keys.group_by { |id| singles[id].first }
      labels = found.to_h do |id,sites|
        label = if sites.empty?
                  :unindexed
                elsif !sites.one?
                  :multiple
                elsif buckets.fetch(sites.first).one?
                  :private_span
                elsif buckets.fetch(sites.first).all? { |key| key.start_with?("p:") }
                  :ambiguous_dispatch
                else
                  :shared_span
                end
        [id,label]
      end
      [labels,singles.size - buckets.size]
    end

    def self.report(data,roots,projects)
      selected = nil
      PaidLimits.measure(data,nil) { |keys| selected = keys }
      groups = Hash.new { |h,k| h[k] = Set.new }
      savings = data.each_with_index.sum do |row,i|
        graph,ids,_,_,missing = row
        model = Minimum.new(graph)
        paid = selected.filter_map { |app,id| id if app == i }.to_set
        open = (model.inputs.keys.to_set & (ids - missing)) - model.close(paid)
        wanted = OpenGuardCauses.classify(row,open).filter_map do |id,reason|
          id if reason == :root && OpenGuardCauses.boundary(graph.rows.fetch(id,[])) == :opaque
        end
        scan = new
        scan.scan(Prism.parse(Input.read(roots.fetch(i))).value)
        labels,delta = partition(scan.sites(wanted))
        yield i,scan,labels,paid if block_given?
        labels.each { |id,label| groups[label] << [i,id] }
        labels.each { |id,label| groups[[:unindexed,id[0]]] << [i,id] if label == :unindexed }
        delta
      end
      masks = CohortCurve.masks(groups.values.reduce(Set.new,:|),projects)
      groups.each { |k,v| p [k,CohortCurve.counts(v,masks)] }
      p optimistic_duplicates: savings
    end
  end
end
