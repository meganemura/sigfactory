# frozen_string_literal: true

require_relative "call_shapes"
require_relative "pinned_dispatch"

module Chain
  class EagerScore < PinnedDispatch
    def initialize(root,project,dir)
      super(root,project)
      @modules = JSON.parse(File.read(File.join(dir,"out/table.json"))).fetch("modules")
    end

    def audit(row,run,scan)
      graph,ids,_,fees = row
      ids.grep_v(/^m:.*#initialize$/).filter_map do |id|
        checks = graph.rows.fetch(id,[]).count { |e| fees.include?(e.source) }
        next if checks.zero?
        states = run[5].fetch(id,[]).flat_map do |request|
          request.last.each_index.map do |j|
            next :unknown unless j.zero?
            values = scan.flow(request)
            next :unknown if values.include?(:unknown) || values.empty?
            call = scan.call_sites(request)&.first
            next :unaligned unless call
            owners = values.map { |klass| FieldLookup.first(@modules,["::#{klass}",false,call.name.to_s])[1] }.uniq
            next :opaque if owners.include?(nil)
            next :multiple if owners.size > 1
            inspect_call(values,call)
          end
        end
        states.concat(Array.new(checks-states.size,:unknown))
        %i[unknown unaligned multiple opaque unmatched shape matched].find { |status| states.include?(status) }
      end.tally
    end
  end
end

if $PROGRAM_NAME == __FILE__
  triples = ARGV.each_slice(3).to_a
  runs,scans = triples.map { |root,project,_| Chain::CallShapes.collect_flow(root,project) }.transpose
  data = Chain::MemoSources.connect(Chain::PaidLimits.prepare(runs),runs)
  triples.each_with_index { |triple,i| p Chain::EagerScore.new(*triple).audit(data[i],runs[i],scans[i]) }
end
