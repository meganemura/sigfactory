# frozen_string_literal: true

require_relative "callback_bodies"

module Chain
  class CallbackHosts < CallbackBodies
    def hosts(table,call)
      return [:receiver] unless !call.receiver || Prism::SelfNode === call.receiver
      owner,singleton = @owners.fetch(call)
      name = owner.delete_prefix("::")
      marker = singleton ? "<#{name}>" : name
      found = table.flat_map do |host,entry|
        %w[objects itself].filter_map do |side|
          next unless entry[side]&.include?(marker)
          kind,key,info = FieldLookup.first(table,[host,side == "itself",call.name.to_s])
          key && info[2] == key.last ? [kind,key,info] : [:gap]
        end
      end.uniq
      return [:gap] if found.empty? || found.include?([:gap])
      found.one? ? found.first : [:multiple]
    end

    def self.report(data,scans,tables,projects)
      groups = Hash.new { |h,k| h[k] = Set.new }
      bodies = Hash.new { |h,k| h[k] = Set.new }
      PaidLimits.measure(data,nil) do |keys|
        data.each_with_index do |(g,ids,_,_,missing,kinds),i|
          paid = keys.filter_map { |app,key| key if app == i }.to_set
          open = (ids - missing).to_set - Minimum.new(g).close(paid)
          open.each do |id|
            next unless id.start_with?("m:") && kinds[id] == :complex_call
            scan = scans[i]
            calls = scan.stopped(g.rows.fetch(id))
            hits = calls.map { |call| scan.hosts(tables[i],call) }.uniq
            hit = hits.one? ? hits.first : [:mixed]
            groups[hit.first] << [i,id]
            bodies[[i,hit]] << [i,id] if hit.size == 3
            yield [i,hit],[i,id],calls if block_given? && hit.size == 3
          end
        end
      end
      masks = CohortCurve.masks(groups.values.reduce(:|),projects)
      groups.each { |k,v| p [k,CohortCurve.counts(v,masks)] }
      p bodies.values.map(&:size).tally
    end

    def stopped(edges)
      edges.select(&:stop).map { |e| @calls.fetch(e) }
    end
  end
end

if $PROGRAM_NAME == __FILE__
  inputs = ARGV.each_slice(4).to_a
  tables = inputs.map { |_,_,dir,_| JSON.parse(File.read(File.join(dir,"out/table.json"))).fetch("modules") }
  runs,scans = inputs.map { |root,project,_,_| Chain::CallbackHosts.collect_flow(root,project) }.transpose
  data = Chain::MemoSources.connect(Chain::PaidLimits.prepare(runs),runs)
  Chain::CallbackHosts.report(data,scans,tables,inputs.map(&:last))
end
