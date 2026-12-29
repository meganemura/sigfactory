# frozen_string_literal: true

require_relative "unsupplied_protocol"

module Chain
  module SelectorGain
    def self.classify(bits)
      return :unused if bits.empty?
      shared = bits.reduce(:&)
      return :empty if shared.zero?
      unique = (shared & (shared - 1)).zero?
      if bits.include?(shared)
        unique ? :single : :unchanged
      else
        unique ? :joint_single : :narrower
      end
    end

    def self.report(data,roots,projects,tables)
      groups = Hash.new { |h,k| h[k] = Set.new }
      EntryStores.report(data,roots,projects) do |i,scan,_,_,known,_|
        _,ids,_,_,missing = data[i]
        open = (ids - missing).grep(/^p:/).to_set - known
        rows = {}
        scan.defs.each do |key,defs|
          next unless defs.one? && (params = defs.first.parameters)
          params.compact_child_nodes.each do |param|
            next unless param.respond_to?(:name) && param.name
            id = scan.parameter_id(key,param.name)
            next unless open.delete?(id)
            writes = ResponseRoute.nodes(defs.first).any? do |n|
              n.type.to_s.start_with?("local_variable_") && !(Prism::LocalVariableReadNode === n) && n.name == param.name
            end
            rows[id] = writes ? nil : UnsuppliedProtocol.profiles(defs.first,param.name)
          end
        end
        raise "Unindexed parameter" unless open.empty?
        _,index = Ordinary.index(tables[i],rows.values.compact.flatten.to_set)
        rows.each do |id,pair|
          %i[all prefix].each_with_index do |mode,j|
            names = pair && pair[j]
            label = names ? classify(names.map { |n| index[n] }) : :rewrite
            groups[[mode,label]] << [i,id]
            groups[[mode,:multi]] << [i,id] if names && names.size > 1
          end
        end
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
  Chain::SelectorGain.report(data,inputs.map(&:first),inputs.map(&:last),tables)
end
