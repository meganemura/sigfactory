# frozen_string_literal: true

require_relative "memo_sources"

module Chain
  module DefinitionNames
    def self.audit(row,run,modules)
      graph,ids,_,fees = row
      counts = Hash.new(0)
      locations = Hash.new { |h,k| h[k] = Set.new }
      modules.each_value do |mod|
        %w[methods own].each { |side| mod.fetch(side).each { |name,info| counts[name] += 1; locations[name] << info } }
      end
      ids.grep_v(/^m:.*#initialize$/).filter_map do |id|
        checks = graph.rows.fetch(id,[]).count { |e| fees.include?(e.source) }
        next if checks.zero?
        names = run[5].fetch(id,[]).flat_map(&:last)
        next :unaligned unless names.size == checks && names.all? { |name| String === name }
        sizes = names.map { |name| counts[name] }
        next :absent if sizes.include?(0)
        if sizes.max > 1
          next :multiple unless names.all? do |name|
            entries = locations[name]
            entries.size == 1 && (entries.first in [String,Integer,^name])
          end
          next :same_location
        end
        paths = names.map { |name| Array(locations[name].first).first.to_s }
        paths.all? { |path| path.start_with?("/runbox/gems/") } ? :single_gem : :single_other
      end.tally
    end
  end
end

if $PROGRAM_NAME == __FILE__
  triples = ARGV.each_slice(3).to_a
  runs = triples.map { |root,project,_| Chain::MemoSources.gather(root,project,extend_contracts: true) }
  data = Chain::MemoSources.connect(Chain::PaidLimits.prepare(runs),runs)
  triples.each_with_index do |(_,_,dir),i|
    modules = JSON.parse(File.read(File.join(dir,"out/table.json"))).fetch("modules")
    p Chain::DefinitionNames.audit(data[i],runs[i],modules)
  end
end
