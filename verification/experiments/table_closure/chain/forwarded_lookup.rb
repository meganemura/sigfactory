# frozen_string_literal: true

require_relative "forwarded_anchors"
require_relative "entry_continuation"

module Chain
  module ForwardedLookup
    def self.resolve(scan,reader,table,call,read,dest)
      kind,key,info = scan.hosts(table,call)
      if kind == :receiver
        return :constructor if call.name == :new || Prism::CallNode === call.receiver
        kind,key,info = FieldLookup.first(table,dest)
      end
      return kind unless key
      return :alias unless info[2] == key.last
      if kind == :gem
        node = reader.body(key,info)
      elsif kind == :app && scan.defs.fetch(key,[]).one? && scan.destination(table,call,key) == :match
        node = scan.defs.fetch(key).first
      end
      return [kind,:unverified] unless node
      bound = ExplicitCeiling.bind(node.parameters,call) if node.parameters
      pair = bound&.find { |_,value| value.equal?(read) }
      return [kind,:unbound] unless pair
      [kind,:bound,EntryContinuation.classify(node.body,pair.first)]
    end

    def self.report(data,roots,projects,tables)
      readers = roots.zip(projects).map { |root,p| PinnedDispatch.new(root,p) }
      groups = Hash.new { |h,k| h[k] = Set.new }
      UnsuppliedUses.report(data,roots,projects,tables) do |i,scan,key,node,name,id,usage|
        next unless usage == :forward
        labels = Set.new
        ForwardedAnchors.destinations(scan,key,node,name,tables[i]) do |call,read,dest|
          labels << resolve(scan,readers[i],tables[i],call,read,dest)
        end
        groups[labels.to_a.sort_by(&:to_s)] << [i,id] unless labels.empty?
      end
      masks = CohortCurve.masks(groups.values.reduce(Set.new,:|),projects)
      groups.each { |k,v| p [k,CohortCurve.counts(v,masks)] }
    end
  end
end
if $PROGRAM_NAME == __FILE__
  inputs = ARGV.each_slice(4).to_a
  runs = inputs.map { |root,project,*| Chain::MemoSources.gather(root,project,extend_contracts: true) }
  data = Chain::MemoSources.connect(Chain::PaidLimits.prepare(runs),runs)
  tables = inputs.map { |_,_,probe,_| JSON.parse(File.read(File.join(probe,"out/table.json"))).fetch("modules") }
  Chain::ForwardedLookup.report(data,inputs.map(&:first),inputs.map(&:last),tables)
end
