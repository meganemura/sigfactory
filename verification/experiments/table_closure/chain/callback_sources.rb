# frozen_string_literal: true

require_relative "callback_hosts"

module Chain
  class CallbackSources < CallbackHosts
    def edge(target,kind,key,expr,requires = [])
      if Prism::CallNode === expr && expr.receiver && !(Prism::SelfNode === expr.receiver)
        @paths ||= {}.compare_by_identity
        @paths[expr] = path(expr.receiver,key)
      end
      super
    end

    def path(node,key)
      trail = []
      seen = Set.new
      loop do
        return [:cycle,nil,trail] unless seen.add?(node)
        if @values&.key?(node)
          node = @values.fetch(node)
          next
        end
        slot = receiver_slot(node,key)
        return [:slot,slot,trail] if slot
        case node
        when Prism::ConstantReadNode,Prism::ConstantPathNode
          return [:constant,node.slice,trail]
        when Prism::CallNode
          return [:self_send,nil,trail] unless node.receiver && !(Prism::SelfNode === node.receiver)
          trail << node.name
          node = node.receiver
        else
          return [node&.type,nil,trail]
        end
      end
    end

    def paths(calls)
      calls.map { |c| @paths.fetch(c) }.uniq
    end

    def self.report(data,scans,tables,projects)
      groups = Hash.new { |h,k| h[k] = Set.new }
      slots = Hash.new { |h,k| h[k] = Set.new }
      PaidLimits.measure(data,nil) do |keys|
        data.each_with_index do |(g,ids,_,_,missing,kinds),i|
          paid = keys.filter_map { |app,key| key if app == i }.to_set
          known = Minimum.new(g).close(paid)
          ((ids - missing).to_set - known).each do |id|
            next unless id.start_with?("m:") && kinds[id] == :complex_call
            scan = scans[i]
            calls = scan.stopped(g.rows.fetch(id))
            next unless calls.all? { |c| scan.hosts(tables[i],c) == [:receiver] }
            paths = scan.paths(calls)
            kind,key,trail = paths.one? ? paths.first : [:mixed,nil,[]]
            if kind == :slot
              slots[[i,key]] << [i,id]
              kind = known.include?(key) ? :closed : :open
            end
            groups[[kind,trail.empty?]] << [i,id]
          end
        end
      end
      masks = CohortCurve.masks(groups.values.reduce(Set.new,:|),projects)
      groups.each { |k,v| p [k,CohortCurve.counts(v,masks)] }
      p slots.values.map(&:size).tally
    end
  end
end
if $PROGRAM_NAME == __FILE__
  inputs = ARGV.each_slice(4).to_a
  tables = inputs.map { |_,_,dir,_| JSON.parse(File.read(File.join(dir,"out/table.json"))).fetch("modules") }
  runs,scans = inputs.map { |root,project,_,_| Chain::CallbackSources.collect_flow(root,project) }.transpose
  data = Chain::MemoSources.connect(Chain::PaidLimits.prepare(runs),runs)
  Chain::CallbackSources.report(data,scans,tables,inputs.map(&:last))
end
