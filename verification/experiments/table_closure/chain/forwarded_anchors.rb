# frozen_string_literal: true

require_relative "unsupplied_uses"
require_relative "consumer_anchors"

module Chain
  class ForwardedAnchors < ConsumerAnchors
    def self.destinations(scan,owner,definition,name,table)
      nodes = ResponseRoute.nodes(definition)
      parents = {}.compare_by_identity
      nodes.each { |n| n.compact_child_nodes.each { |child| parents[child] = n } }
      nodes.grep(Prism::LocalVariableReadNode).filter_map do |read|
        next unless read.name == name && read.depth.zero?
        parent = parents[read]
        if Prism::InstanceVariableWriteNode === parent && !owner[1]
          next scan.field(owner,parent.name)
        end
        parent = parents[parents[parent]] if Prism::AssocNode === parent && Prism::KeywordHashNode === parents[parent]
        next :indirect unless Prism::ArgumentsNode === parent && Prism::CallNode === parents[parent]
        call = parents[parent]
        dest = scan.origin(call,owner)
        next :receiver unless dest
        unless scan.defs.fetch(dest,[]).one?
          yield call,read,dest if block_given?
          next :external
        end
        next :lookup unless scan.destination(table,call,dest) == :match
        params = scan.defs.fetch(dest).first.parameters
        binding = ExplicitCeiling.bind(params,call) if params
        pair = binding&.find { |_,expr| expr.equal?(read) }
        pair ? scan.parameter_id(dest,pair.first) : :shape
      end
    end

    def evidence(source,destinations)
      targets = destinations.grep(String).select { |key| @table.sources.key?(key) && key != source }
      return :unmapped if targets.empty?
      other = reach(targets,@table.sources,source)
      tags = other.flat_map { |id| @table.values.fetch(id).to_a }.to_set
      return :empty if tags.empty?
      tags == Set["nil"] ? :nil_only : :non_nil
    end

    def self.report(data,roots,projects,tables)
      models = data.map { |row| new(row) }
      groups = Hash.new { |h,k| h[k] = Set.new }
      UnsuppliedUses.report(data,roots,projects,tables) do |i,scan,key,node,name,id,usage|
        next unless usage == :forward
        paths = destinations(scan,key,node,name,tables[i])
        groups[models[i].evidence(id,paths)] << [i,id]
        paths.each { |path| groups[[:route,String === path ? path[0] : path]] << [i,id] }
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
  Chain::ForwardedAnchors.report(data,inputs.map(&:first),inputs.map(&:last),tables)
end
