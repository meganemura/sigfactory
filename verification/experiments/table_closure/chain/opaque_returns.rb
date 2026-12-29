# frozen_string_literal: true

require_relative "opaque_self"

module Chain
  class OpaqueReturns
    def self.state(row,scan,known,base,raw)
      kind,owner, = row
      id = scan.method_id(owner)
      return [kind,:outside] unless raw.values.key?(id)
      level = base.include?(id) ? :base : known.include?(id) ? :paid : :open
      [kind,level,raw.values[id].size]
    end

    def self.report(pairs,projects,tables)
      indexes = tables.map { OpaqueSelf.new(_1) }
      groups = Hash.new { |h,k| h[k] = Set.new }
      owners = Hash.new { |h,k| h[k] = Set.new }
      OpaqueReceivers.report(pairs,projects,tables) do |i,id,calls,scan,_,known,base,raw|
        paths = calls.map { |call| OpaqueChains.path(call) }
        next if paths.all?(&:one?)
        next unless paths.all? { |path| OpaqueReceivers.receiver(path.first,nil).first == :self }
        rows = []
        paths.each do |path|
          indexes[i].lookup(scan.lexical(path.last),path.first.name.to_s) { |row| rows << [path,row] }
        end
        next unless rows.size == paths.size
        states = rows.filter_map do |path,row|
          next if path.one?
          owners[[i,row[1]]] << [i,id]
          state(row,scan,known,base,raw)
        end.uniq
        groups[states.one? ? states.first : :mixed] << [i,id]
      end
      masks = CohortCurve.masks(groups.values.reduce(Set.new,:|),projects)
      groups.each { |k,ids| p [k,CohortCurve.counts(ids,masks)] }
      p owners.values.map(&:size).tally
    end
  end
end
