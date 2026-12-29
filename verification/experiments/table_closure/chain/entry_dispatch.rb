# frozen_string_literal: true

require_relative "entry_shapes"
require_relative "result_consumers"

module Chain
  class EntryDispatch < ResultConsumers
    def destination(table,call,target)
      return :constructor if target.last == "initialize" && !target[1]
      kind,key,info = hosts(table,call)
      if kind == :receiver
        return :receiver unless Prism::ConstantReadNode === call.receiver || Prism::ConstantPathNode === call.receiver
        return :constructor if call.name == :new
        dest = origin(call,@owners.fetch(call))
        return :receiver unless dest
        kind,key,info = FieldLookup.first(table,dest)
      end
      return :gap unless key && info[2] == key.last
      return :different unless key == target
      node = defs.fetch(target).first
      @paths.fetch(node) == info[0] && node.location.start_line == info[1] ? :match : :location
    end

    def survey(table,singles)
      @owners = {}.compare_by_identity
      defs.each do |owner,rows|
        rows.each { |d| ResponseRoute.nodes(d).grep(Prism::CallNode).each { |c| @owners[c] = owner } }
      end
      calls = @owners.keys.group_by(&:name)
      defs.each do |key,rows|
        next unless rows.one? && (params = rows.first.parameters)
        params.compact_child_nodes.each do |param|
          next unless param.respond_to?(:name) && param.name
          id = parameter_id(key,param.name)
          next unless singles.include?(id)
          name = key.last == "initialize" && !key[1] ? :new : key.last.to_sym
          candidates = calls.fetch(name,[])
          bindings = candidates.map { |c| Binding.match(params,c) }
          next unless EntryShapes.classify(param,bindings).last == :unknown
          statuses = candidates.zip(bindings).filter_map do |call,binding|
            next unless Hash === binding
            [destination(table,call,key),AllocationPool::LITERALS.key?(binding.fetch(param.name).last.type)]
          end
          yield id,statuses
        end
      end
    end

    def self.report(data,roots,projects,tables)
      groups = Hash.new { |h,k| h[k] = Set.new }
      counts = Hash.new(0)
      EntryStores.report(data,roots,projects) do |i,_,entries,_|
        scan = new
        root = roots[i]
        Dir.glob("#{root}/app/**/*.rb").reject { |f| f.include?("/vendor/") }.each do |file|
          scan.add_file(Prism.parse_file(file).value,file.sub(root,"/runbox/app"))
        end
        scan.survey(tables[i],entries.values.select(&:one?).flatten.to_set) do |id,statuses|
          groups[statuses.map(&:first).uniq.sort] << [i,id]
          statuses.each { |pair| counts[pair] += 1 }
        end
      end
      masks = CohortCurve.masks(groups.values.reduce(Set.new,:|),projects)
      groups.each { |k,v| p [k,CohortCurve.counts(v,masks)] }
      p counts
    end
  end
end

if $PROGRAM_NAME == __FILE__
  inputs = ARGV.each_slice(4).to_a
  runs = inputs.map { |root,project,*| Chain::MemoSources.gather(root,project,extend_contracts: true) }
  data = Chain::MemoSources.connect(Chain::PaidLimits.prepare(runs),runs)
  tables = inputs.map { |_,_,probe,_| JSON.parse(File.read(File.join(probe,"out/table.json"))).fetch("modules") }
  Chain::EntryDispatch.report(data,inputs.map(&:first),inputs.map(&:last),tables)
end
