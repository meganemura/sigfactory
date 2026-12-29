# frozen_string_literal: true

require_relative "explicit_ceiling"
require_relative "guard_table"

module Chain
  module UnsuppliedUses
    def self.classify(definition,name)
      parents = {}.compare_by_identity
      nodes = ResponseRoute.nodes(definition)
      nodes.each { |node| node.compact_child_nodes.each { |child| parents[child] = node } }
      reads = nodes.grep(Prism::LocalVariableReadNode).select { |r| r.name == name }
      return :no_read if reads.empty?
      return :scope if reads.any? { |r| !r.depth.zero? }
      return :write if nodes.any? { |n| n.type.to_s.start_with?("local_variable_") && n.name == name && !(Prism::LocalVariableReadNode === n) }
      labels = reads.map do |r|
        parent = parents[r]
        if Prism::CallNode === parent && parent.receiver.equal?(r)
          %i[to_i to_s to_f to_a to_h to_sym to_str to_int].include?(parent.name) ? :conversion : :receiver
        elsif Prism::ArgumentsNode === parent || Prism::BlockArgumentNode === parent ||
              Prism::InstanceVariableWriteNode === parent || Prism::LocalVariableWriteNode === parent ||
              (Prism::AssocNode === parent && parent.value.equal?(r))
          :forward
        else
          :other
        end
      end.uniq
      labels.one? ? labels.first : :mixed
    end

    def self.report(data,roots,projects,tables)
      groups = Hash.new { |h,k| h[k] = Set.new }
      ExplicitCeiling.report(data,roots,projects,tables) do |i,scan,statuses,known|
        ids = statuses.reject { |_,v| %i[other literal unknown].include?(v) }.keys.to_set
        table = GuardTable.new(data[i]).solve
        support = table.support
        ids.each do |id|
          next unless support.key?(id)
          groups[:guard] << [i,id]
          groups[:non_nil] << [i,id] unless table.values[id] == Set["nil"]
          groups[:extra].merge((support[id] - known - ids).map { |v| [i,v] })
        end
        scan.defs.each do |key,rows|
          next unless rows.one? && (params = rows.first.parameters)
          params.compact_child_nodes.each do |param|
            next unless param.respond_to?(:name) && param.name
            id = scan.parameter_id(key,param.name)
            next unless ids.delete?(id)
            usage = classify(rows.first,param.name)
            yield i,scan,key,rows.first,param.name,id,usage if block_given?
            groups[usage] << [i,id]
          end
        end
        ids.each { |id| groups[:unindexed] << [i,id] }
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
  Chain::UnsuppliedUses.report(data,inputs.map(&:first),inputs.map(&:last),tables)
end
