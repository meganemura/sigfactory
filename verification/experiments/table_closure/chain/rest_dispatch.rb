# frozen_string_literal: true

require_relative "shared_readers"

module Chain
  class RestDispatch < PinnedDispatch
    # Check acceptance only. No mapping of rest elements to value slots.
    def accepts?(params,call)
      return true if super
      return false unless params && params.posts.empty? && params.keywords.empty?
      return false unless params.requireds.all? { |arg| Prism::RequiredParameterNode === arg }
      return false if params.keyword_rest && !(Prism::KeywordRestParameterNode === params.keyword_rest)
      return false if params.rest && !(Prism::RestParameterNode === params.rest)
      n = CallShapes.arity(call)
      return false unless n && n >= params.requireds.size
      !!params.rest || n <= params.requireds.size + params.optionals.size
    end
  end
end

if $PROGRAM_NAME == __FILE__
  pairs = ARGV.each_slice(2).to_a
  runs,scans = pairs.map { Chain::CallShapes.collect_flow(*_1) }.transpose
  data = Chain::MemoSources.connect(Chain::PaidLimits.prepare(runs),runs)
  [false,true].each do |assume_cache|
    rows = pairs.flat_map.with_index do |pair,i|
      scan = assume_cache ? Chain::SharedReaders.new(pair.last,scans[i]) : scans[i]
      Chain::RestDispatch.groups(*pair,data[i],runs[i],scan)
    end
    p assume_cache: assume_cache, steps: rows.flatten.tally, rows: rows.size, matched: rows.count { |r| r.all?(:matched) }
  end
end
