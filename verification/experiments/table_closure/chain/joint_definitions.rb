# frozen_string_literal: true

require_relative "joint_messages"

module Chain
  class JointDefinitions
    def self.status(entries,name)
      return :absent if entries.empty?
      return :opaque unless entries.all? { |info| Array === info && String === info.first &&
        info.first.match?(%r{\A/runbox/(app|gems)/}) && info[2] == name }
      entries.uniq.one? ? :single : :multiple
    end

    def self.report(data,runs,projects,tables,opaque: nil)
      groups = Hash.new { |h,k| h[k] = Set.new }
      cache = {}
      locations = {}
      JointMessages.report(data,runs,projects) do |i,id,calls|
        states = calls.map do |name|
          cache[[i,name]] ||= begin
            entries = []
            tables[i].each_value do |mod|
              %w[methods own].each do |side|
                methods = mod.fetch(side)
                entries << methods[name] if methods.key?(name)
              end
            end
            locations[[i,name]] = entries
            status(entries,name)
          end
        end
        state = %i[absent opaque multiple single].find { |kind| states.include?(kind) }
        groups[state] << [i,id]
        opaque.call(i,id,calls.to_h { |name| [name,locations.fetch([i,name])] }) if opaque && state == :opaque
        yield i,id,calls.map { |name| locations.fetch([i,name]).first } if block_given? && state == :single
      end
      masks = CohortCurve.masks(groups.values.reduce(Set.new,:|),projects)
      groups.each { |key,ids| p [key,CohortCurve.counts(ids,masks)] }
      p cache.values.tally
    end
  end
end
if $PROGRAM_NAME == __FILE__
  triples = ARGV.each_slice(3).to_a
  runs = triples.map { |root,project,_| Chain::MemoSources.gather(root,project,extend_contracts: true) }
  tables = triples.map { |_,_,dir| JSON.parse(File.read(File.join(dir,"out/table.json"))).fetch("modules") }
  Chain::JointDefinitions.report(Chain::MemoSources.connect(Chain::PaidLimits.prepare(runs),runs),runs,triples.map { _1[1] },tables)
end
