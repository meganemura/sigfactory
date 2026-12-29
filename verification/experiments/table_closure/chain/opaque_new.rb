# frozen_string_literal: true

require_relative "opaque_constants"

module Chain
  class OpaqueNew < OpaqueConstants
    def initialize(table)
      super
      @names = @canonical | table.fetch("others") | table.fetch("later")
    end

    def classify(call,key)
      spelling = call.receiver.slice
      name = spelling.delete_prefix("::")
      return :dynamic unless name.match?(/\A[A-Z]\w*(?:::[A-Z]\w*)*\z/)
      parts = name.split("::")
      unless spelling.start_with?("::")
        return :scope unless key
        owner = key.first.delete_prefix("::")
        ancestors = @modules.dig(owner,"objects")
        return :scope unless ancestors&.any?
        nesting = owner.split("::")
        prefixes = nesting.each_index.map { |i| nesting.take(i+1).join("::") }
        return :shadow if (prefixes | ancestors).any? { |s| @names.include?("#{s}::#{parts.first}") }
      end
      return :missing unless parts.each_index.all? { |i| @canonical.include?(parts.take(i+1).join("::")) }
      return :nonclass unless @modules.dig(name,"class")
      @modules.fetch(name).fetch("itself").each do |entry|
        eigen = entry.start_with?("<") && entry.end_with?(">")
        methods = eigen ? @modules.dig(entry[1...-1],"own") : @modules.dig(entry,"methods")
        return :gap unless methods
        next unless methods.key?("new")
        info = methods["new"]
        return :undefined if info.nil?
        return :class_native if entry == "Class" && info == 0
        return :opaque unless Array === info && info.last == "new"
        yield entry,info if block_given?
        return info.first.include?("/gems/") ? :gem : :other
      end
      :missing
    end

    def self.report(pairs,projects,tables)
      indexes = tables.map { new(_1) }
      groups = Hash.new { |h,k| h[k] = Set.new }
      implementations = Hash.new { |h,k| h[k] = Set.new }
      OpaqueReceivers.report(pairs,projects,tables.map { _1.fetch("modules") }) do |i,id,calls,scan|
        paths = calls.map { |call| OpaqueChains.path(call) }
        next unless paths.all? { |p| OpaqueReceivers.receiver(p.first,nil).first == :constant }
        constructors = paths.select { |p| p.first.name == :new }
        next if constructors.empty?
        states = constructors.map do |path|
          indexes[i].classify(path.first,scan.lexical(path.last)) do |owner,info|
            implementations[[owner,info.first.split("/gems/").last,info[1]]] << [i,id]
          end
        end.uniq
        groups[[states.one? ? states.first : :mixed,paths.all?(&:one?),paths.size == constructors.size]] << [i,id]
      end
      masks = CohortCurve.masks(groups.values.reduce(Set.new,:|),projects)
      groups.each { |k,ids| p [k,CohortCurve.counts(ids,masks)] }
      p implementations.values.map(&:size).tally
    end
  end
end
