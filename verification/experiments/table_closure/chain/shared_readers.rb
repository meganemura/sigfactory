# frozen_string_literal: true

require_relative "pinned_dispatch"

module Chain
  # Counterfactual only. Never modify the strict receiver sets.
  class SharedReaders
    def initialize(project,scan)
      @reader = CachedReceivers.new(project)
      @scan = scan
      @cache = {}
    end

    def call_sites(request)
      @scan.call_sites(request)
    end

    def flow(request)
      key = request.first
      values = @cache.fetch(key) { @cache[key] = @reader.candidates(key) }
      values ? values - [:unknown] : @scan.flow(request)
    end
  end
end

if $PROGRAM_NAME == __FILE__
  pairs = ARGV.each_slice(2).to_a
  runs,scans = pairs.map { Chain::CallShapes.collect_flow(*_1) }.transpose
  data = Chain::MemoSources.connect(Chain::PaidLimits.prepare(runs),runs)
  rows = pairs.flat_map.with_index do |pair,i|
    scan = Chain::SharedReaders.new(pair.last,scans[i])
    Chain::PinnedDispatch.groups(*pair,data[i],runs[i],scan)
  end
  p steps: rows.flatten.tally, rows: rows.size, matched: rows.count { |r| r.all?(:matched) }
end
