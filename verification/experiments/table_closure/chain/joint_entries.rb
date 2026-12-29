# frozen_string_literal: true

require_relative "entry_dispatch"
require_relative "symbolic_results"

module Chain
  class JointEntries < EntryDispatch
    def evidence(row,known,paid)
      @known = known
      @terms = SymbolicResults.new(row,paid)
    end

    def receiver_origin(call)
      key = @owners.fetch(call)
      node = call.receiver
      seen = Set.new
      while seen.add?(node)
        if block_given?
          slot = case node
                 when Prism::InstanceVariableReadNode then field(key,node.name) unless key[1]
                 when Prism::CallNode
                   dest = origin(node,key)
                   method_id(dest) if dest && dest.last != "initialize" && !node.safe_navigation?
                 end
          yield slot if slot
        end
        case node
        when Prism::LocalVariableReadNode
          rows = defs.fetch(key)
          return :scope unless rows.one? && node.depth.zero?
          params = rows.first.parameters&.compact_child_nodes || []
          writes = ResponseRoute.nodes(rows.first).select do |n|
            n.type.to_s.start_with?("local_variable_") && !(Prism::LocalVariableReadNode === n) &&
              n.name == node.name && n.location.start_offset < node.location.start_offset
          end
          if writes.empty?
            return :local unless params.any? { |p| p.respond_to?(:name) && p.name == node.name }
            yield parameter_id(key,node.name) if block_given?
            return :parameter
          end
          return :rebound unless writes.one? && Prism::LocalVariableWriteNode === writes.first
          node = writes.first.value
        when Prism::InstanceVariableReadNode then return :field
        when Prism::CallNode
          if node.name == :new && (Prism::ConstantReadNode === node.receiver || Prism::ConstantPathNode === node.receiver)
            return :constructed
          end
          return :self_result if !node.receiver || Prism::SelfNode === node.receiver
          return :other_result
        else
          return AllocationPool::LITERALS.key?(node.type) ? :literal : node.type
        end
      end
      :cycle
    end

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
          if status == :receiver
            evidence = :no_slot
            family = receiver_origin(call) do |id|
              next unless @known
              evidence = @known.include?(id) ? SymbolicResults.kind(@terms.terms(id)) : :outside
            end
            yield family,actual.keys
            yield [:evidence,evidence],actual.keys
          end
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
      EntryStores.report(data,roots,projects) do |i,_,entries,_,known,chosen|
        scan = new
        scan.evidence(data[i],known,chosen.filter_map { |app,id| id if app == i }.to_set)
        root = roots[i]
        Dir.glob("#{root}/app/**/*.rb").reject { |f| f.include?("/vendor/") }.each do |file|
          scan.add_file(Prism.parse_file(file).value,file.sub(root,"/runbox/app"))
        end
        scan.survey_joint(tables[i],entries) do |label,ids|
          groups[label].merge(ids.map { |id| [i,id] })
        end
      end
      closed = groups.select { |k,_| Array === k && !%i[no_slot outside].include?(k.last) }.values.reduce(Set.new,:|)
      groups[:closed_any] = closed
      groups[:no_candidate] = groups[:receiver] - groups[[:evidence,:outside]] - closed
      groups[:outside_only] = groups[[:evidence,:outside]] - closed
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
