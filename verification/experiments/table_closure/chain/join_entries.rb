# frozen_string_literal: true

require_relative "join_sites"
require_relative "formal_tuples"

module Chain
  class JoinEntries
    def self.preuse?(params,name)
      ResponseRoute.nodes(params).any? do |n|
        n.respond_to?(:name) && n.name == name && n.type.to_s.start_with?("local_variable_")
      end
    end

    def self.report(data,pairs,projects)
      calls = pairs.map { |root,_| ResponseRoute.nodes(Prism.parse(Input.read(root)).value).grep(Prism::CallNode).group_by(&:name) }
      groups = Hash.new { |h,k| h[k] = Set.new }
      counts = Hash.new(0)
      JoinSites.report(data,pairs,projects) do |i,id,key,kind,node|
        next unless kind == :entry
        param = node.parameters.compact_child_nodes.find { |p| p.respond_to?(:name) && key.end_with?("(#{p.name})") }
        name = param.name
        counts[[node.body&.type,preuse?(node.parameters,name),param.respond_to?(:value)]] += 1
        sites = calls[i].fetch(node.name,[])
        if node.name == :initialize
          owner = key.split("#").first.split("::").last
          sites += calls[i].fetch(:new,[]).select { |c| c.receiver&.slice&.split("::")&.last == owner }
        end
        values = sites.filter_map do |call|
          args = FormalTuples.match(node,call)
          args[name]&.last if Hash === args
        end
        values << param.value if param.respond_to?(:value)
        types = values.map { |v| BasePremises.tags(v) }
        counts[:nil_only] += 1 if types.compact.uniq == [Set["nil"]]
        counts[:has_matched_value] += 1 if values.size > (param.respond_to?(:value) ? 1 : 0)
        state = if values.empty? then :none
                elsif types.compact.empty? then :opaque
                elsif types.include?(nil) then :partial
                elsif types.uniq.one? then :same
                else :different end
        groups[state] << [i,id]
      end
      masks = CohortCurve.masks(groups.values.reduce(Set.new,:|),projects)
      groups.each { |key,ids| p [key,CohortCurve.counts(ids,masks)] }
      p counts
    end
  end
end

if $PROGRAM_NAME == __FILE__
  pairs = ARGV.each_slice(2).to_a
  runs = pairs.map { Chain::MemoSources.gather(*_1,extend_contracts: true) }
  Chain::JoinEntries.report(Chain::MemoSources.connect(Chain::PaidLimits.prepare(runs),runs),pairs,pairs.map(&:last))
end
