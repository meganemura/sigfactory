# frozen_string_literal: true

require_relative "opaque_chains"

module Chain
  class OpaqueSelf
    def initialize(table)
      @table = table
      @hosts = Hash.new { |h,k| h[k] = [] }
      table.each do |name,row|
        row.fetch("objects").each { |entry| @hosts[entry] << [name,false] } if row["class"]
        row.fetch("itself").each { |entry| @hosts[entry] << [name,true] }
      end
    end

    def lookup(key,name)
      return :scope unless key
      owner = key.first.delete_prefix("::")
      hosts = @hosts[key[1] ? "<#{owner}>" : owner].uniq
      return :absent if hosts.empty?
      rows = hosts.map { |host| FieldLookup.first(@table,[*host,name]) }
      return :unknown unless rows.all? { |kind,_,info| %i[app gem].include?(kind) && info.last == name }
      return :divergent if rows.uniq.size > 1
      yield rows.first if block_given?
      hosts.one? ? :one : :shared
    end

    def self.report(pairs,projects,tables)
      indexes = tables.map { new(_1) }
      groups = Hash.new { |h,k| h[k] = Set.new }
      OpaqueReceivers.report(pairs,projects,tables) do |i,id,calls,scan|
        paths = calls.map { |call| OpaqueChains.path(call) }
        next unless paths.all? { |path| OpaqueReceivers.receiver(path.first,nil).first == :self }
        states = paths.map { |path| indexes[i].lookup(scan.lexical(path.last),path.first.name.to_s) }
        status = %i[scope absent unknown divergent shared one].find { states.include?(_1) }
        groups[[status,paths.all?(&:one?)]] << [i,id]
      end
      masks = CohortCurve.masks(groups.values.reduce(Set.new,:|),projects)
      groups.each { |k,ids| p [k,CohortCurve.counts(ids,masks)] }
    end
  end
end
