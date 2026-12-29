# frozen_string_literal: true

require_relative "callback_hosts"

module Chain
  class InheritedRoots < CallbackHosts
    def edge(target,kind,key,expr,requires = [])
      before = graph.rows.fetch(target,[]).size
      result = super
      if Prism::CallNode === expr
        @sites ||= {}.compare_by_identity
        graph.rows.fetch(target,[]).drop(before).each do |e|
          @sites[e] ||= [key,expr] if e.stop
        end
      end
      result
    end

    def root(node)
      seen = Set.new
      depth = 0
      while seen.add?(node)
        if @values&.key?(node)
          node = @values.fetch(node)
        elsif Prism::CallNode === node
          return [node,depth] if !node.receiver || Prism::SelfNode === node.receiver
          node = node.receiver
          depth += 1
        else
          break
        end
      end
    end

    def classify_root(e,table,known,g)
      key,expr = @sites[e]
      call,depth = root(expr)
      return [:other] unless call
      @owners[call] = key
      kind,dest = hosts(table,call)
      return [kind] unless dest
      return [:local] if dest.take(2) == key.take(2)
      id = method_id(dest)
      status = if known.include?(id)
                 :closed
               elsif g.rows.key?(id)
                 :open
               else
                 kind
               end
      [status,depth.zero?]
    end

    def self.report(data,scans,tables,projects)
      groups = Hash.new { |h,k| h[k] = Set.new }
      overlapping = Hash.new { |h,k| h[k] = Set.new }
      PaidLimits.measure(data,nil) do |keys|
        data.each_with_index do |(g,ids,_,_,missing,_),i|
          paid = keys.filter_map { |app,key| key if app == i }.to_set
          model = Minimum.new(g)
          known = model.close(paid)
          ((ids - missing).to_set & model.forced - known).each do |id|
            labels = g.rows.fetch(id).select(&:stop).map { |e| scans[i].classify_root(e,tables[i],known,g) }.uniq
            labels.each { |label| overlapping[label] << [i,id] if %i[closed open].include?(label.first) }
            groups[labels.one? ? labels.first : [:mixed]] << [i,id]
          end
        end
      end
      masks = CohortCurve.masks(groups.values.reduce(Set.new,:|),projects)
      groups.each { |k,v| p [k,CohortCurve.counts(v,masks)] }
      overlapping.each { |k,v| p [:any,k,CohortCurve.counts(v,masks)] }
    end
  end
end
if $PROGRAM_NAME == __FILE__
  inputs = ARGV.each_slice(4).to_a
  tables = inputs.map { |_,_,dir,_| JSON.parse(File.read(File.join(dir,"out/table.json"))).fetch("modules") }
  runs,scans = inputs.map { |root,project,_,_| Chain::InheritedRoots.collect_flow(root,project) }.transpose
  data = Chain::MemoSources.connect(Chain::PaidLimits.prepare(runs),runs)
  Chain::InheritedRoots.report(data,scans,tables,inputs.map(&:last))
end
