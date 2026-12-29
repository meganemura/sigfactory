# frozen_string_literal: true

require_relative "package_returns"

module Chain
  class PackageDispatch < PackageReturns
    def candidate(call,table,index)
      receiver = call.receiver
      if Prism::ConstantReadNode === receiver || Prism::ConstantPathNode === receiver
        name = receiver.slice.delete_prefix("::")
        return :unknown unless name.match?(/\A[A-Z]\w*(?:::[A-Z]\w*)*\z/)
        routes = [[name,true]]
      else
        values = classes(receiver)
        return :unknown if values.empty? || values.include?(:unknown)
        routes = values.map { |type| [type,false] }
      end
      hits = routes.map do |type,side|
        kind,key,info = FieldLookup.first(table,[type,side,call.name.to_s])
        next kind unless key
        next :alias unless info[2] == key.last
        index.include?(key) ? :signed : :other
      end.uniq
      hits.one? ? hits.first : :mixed
    end

    def self.report(data,scans,indices,projects,tables)
      statuses = Hash.new { |h,k| h[k] = Set.new }
      collisions = Set.new
      others = tables.zip(indices).map do |table,index|
        names = Set.new
        table.each do |owner,entry|
          %w[own methods].each do |side|
            entry.fetch(side,{}).each_key do |name|
              names << name unless index.include?(["::#{owner}",side == "own",name])
            end
          end
        end
        names
      end
      measure(data,scans,indices,projects,tables) do |i,id,call|
        statuses[[i,id]] << scans[i].candidate(call,tables[i],indices[i])
        collisions << [i,id] if others[i].include?(call.name.to_s)
      end
      masks = CohortCurve.masks(statuses.keys.to_set,projects)
      statuses.keys.group_by { |key| statuses[key].to_a.sort }.each do |label,ids|
        p [label,CohortCurve.counts(ids.to_set,masks)]
      end
      p [:collision,CohortCurve.counts(collisions,masks)]
    end
  end
end
if $PROGRAM_NAME == __FILE__
  inputs = ARGV.each_slice(5).to_a
  tables = []
  indices = inputs.map do |_,_,probe,dir,_|
    table = JSON.parse(File.read(File.join(probe,"out/table.json"))).fetch("modules")
    tables << table
    Chain::PackageDispatch.inventory(table,dir)
  end
  runs,scans = inputs.map { |root,project,*| Chain::PackageDispatch.collect_flow(root,project) }.transpose
  data = Chain::MemoSources.connect(Chain::PaidLimits.prepare(runs),runs)
  Chain::PackageDispatch.report(data,scans,indices,inputs.map(&:last),tables)
end
