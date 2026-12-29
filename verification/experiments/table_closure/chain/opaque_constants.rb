# frozen_string_literal: true

require_relative "opaque_chains"

module Chain
  class OpaqueConstants
    def initialize(table)
      @modules = table.fetch("modules")
      @canonical = table.fetch("constants").to_set
      @nested = (@canonical.to_a + table.fetch("others") + table.fetch("later"))
        .select { _1.include?("::") }.map { _1.split("::").last }.to_set
    end

    def screen(call)
      spelling = call.receiver.slice
      name = spelling.delete_prefix("::")
      return :dynamic unless name.match?(/\A[A-Z]\w*(?:::[A-Z]\w*)*\z/)
      parts = name.split("::")
      return :collision if !spelling.start_with?("::") && @nested.include?(parts.first)
      return :missing unless parts.each_index.all? { |i| @canonical.include?(parts.take(i+1).join("::")) }
      kind,_,info = FieldLookup.first(@modules,[name,true,call.name.to_s])
      return :unlocated unless info && info.last == call.name.to_s && info[1].is_a?(Integer)
      kind
    end

    def self.report(pairs,projects,tables)
      indexes = tables.map { new(_1) }
      groups = Hash.new { |h,k| h[k] = Set.new }
      forms = Hash.new { |h,k| h[k] = Set.new }
      OpaqueReceivers.report(pairs,projects,tables.map { _1.fetch("modules") }) do |i,id,calls|
        paths = calls.map { |call| OpaqueChains.path(call) }
        next unless paths.all? { |p| OpaqueReceivers.receiver(p.first,nil).first == :constant }
        states = paths.map { |p| indexes[i].screen(p.first) }.uniq
        groups[states.one? ? states.first : :mixed] << [i,id]
        forms[[paths.all?(&:one?),paths.any? { |p| p.first.name == :new }]] << [i,id]
      end
      masks = CohortCurve.masks(groups.values.reduce(Set.new,:|),projects)
      [groups,forms].each { |g| g.each { |k,ids| p [k,CohortCurve.counts(ids,masks)] } }
    end
  end
end
