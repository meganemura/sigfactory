# frozen_string_literal: true

require_relative "entry_dispatch"

module Chain
  class JointEntries < EntryDispatch
    def survey_joint(table,entries)
      @owners = {}.compare_by_identity
      defs.each do |owner,rows|
        rows.each { |d| ResponseRoute.nodes(d).grep(Prism::CallNode).each { |c| @owners[c] = owner } }
      end
      calls = @owners.keys.group_by(&:name)
      defs.each do |key,rows|
        ids = entries.fetch(method_id(key),[])
        next unless ids.size > 1 && rows.one? && (params = rows.first.parameters)
        name = key.last == "initialize" && !key[1] ? :new : key.last.to_sym
        sites = calls.fetch(name,[])
        yield :indexed,ids
        yield :named,ids unless sites.empty?
        sites.each do |call|
          values = Binding.match(params,call)
          next unless Hash === values
          yield :layout,ids
          actual = {}
          values.each do |formal,(kind,expr)|
            id = parameter_id(key,formal)
            actual[id] = expr if kind == :actual && ids.include?(id)
          end
          next if actual.size < 2
          yield :joint,actual.keys
          status = destination(table,call,key)
          yield status,actual.keys
          tagged = actual.select { |_,expr| AllocationPool::LITERALS.key?(expr.type) }.keys
          yield :tagged,tagged if tagged.size >= 2
          next unless status == :match
          yield :all_supplied,ids if actual.size == ids.size
          yield :matched_literal,tagged unless tagged.empty?
          yield :matched_pair,tagged if tagged.size >= 2
        end
      end
    end

    def self.report(data,roots,projects,tables)
      groups = Hash.new { |h,k| h[k] = Set.new }
      EntryStores.report(data,roots,projects) do |i,_,entries,_|
        scan = new
        root = roots[i]
        Dir.glob("#{root}/app/**/*.rb").reject { |f| f.include?("/vendor/") }.each do |file|
          scan.add_file(Prism.parse_file(file).value,file.sub(root,"/runbox/app"))
        end
        scan.survey_joint(tables[i],entries) do |label,ids|
          groups[label].merge(ids.map { |id| [i,id] })
        end
      end
      masks = CohortCurve.masks(groups.values.reduce(Set.new,:|),projects)
      groups.each do |label,ids|
        p [label,ids.map { |i,id| [i,SignatureFloor.method_key(id)] }.uniq.size,CohortCurve.counts(ids,masks)]
      end
    end
  end
end
if $PROGRAM_NAME == __FILE__
  inputs = ARGV.each_slice(4).to_a
  runs = inputs.map { |root,project,*| Chain::MemoSources.gather(root,project,extend_contracts: true) }
  data = Chain::MemoSources.connect(Chain::PaidLimits.prepare(runs),runs)
  tables = inputs.map { |_,_,probe,_| JSON.parse(File.read(File.join(probe,"out/table.json"))).fetch("modules") }
  Chain::JointEntries.report(data,inputs.map(&:first),inputs.map(&:last),tables)
end
