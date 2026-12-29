# frozen_string_literal: true

# Compare two private renamable.rb output folders from the same sources
# and tool versions. Optionally supply a JSON array of target names
# predicted to become renamable before editing the signatures.
# Only aggregate counts leave this report. The difference measures a
# batch, not the causal contribution of any individual declaration.
require_relative "renamable"

module TypingImpact
  module_function

  def verdict(folder, index, method)
    path = Renamable.refs_file(folder, index)
    return :unknown unless File.file?(path)

    head, *lines = File.readlines(path)
    return :unknown unless head

    header = JSON.parse(head)
    raise ArgumentError, "Mismatched method at index #{index}" unless header.fetch("method") == method
    return :unknown unless header.fetch("err", "").empty?

    rows = lines.map { JSON.parse(_1) }
    results = rows.filter_map { _1["result"] }
    return :unknown unless results.one?

    complete = results.first["complete"]
    return :unknown unless [true, false].include?(complete)

    blockers = rows.filter_map { _1["blocker"] }
    assumptions = rows.filter_map { _1["assumption"] }
    result = results.first
    return :unknown unless header["exit"] == (complete ? 0 : 1) && result["method"] == method.fetch("target")
    return :unknown unless result["blockers"] == blockers.size && result["assumptions"] == assumptions.size

    answer = Renamable::Answer.new(target: method.fetch("target"), renamable: complete, blockers:, assumptions:, causes: {})
    return :fixed if Refusals.fixed?(answer)
    return :blocked unless complete
    return :on_gems if assumptions.any? { _1.fetch("reason").start_with?(Renamable::ON_GEMS) }

    :allowed
  rescue JSON::ParserError
    :unknown
  end

  def snapshot(folder)
    names = {}
    JSON.parse(File.read(File.join(folder, "methods.json"))).each_with_index do |method, index|
      name = method.fetch("target")
      raise ArgumentError, "Duplicate target at index #{index}" if names.key?(name)

      names[name] = verdict(folder, index, method)
    end
    names
  end

  def totals(rows)
    counts = rows.values.tally
    { free: rows.size - counts.fetch(:unknown, 0) - counts.fetch(:fixed, 0),
      allowed: counts.fetch(:allowed, 0), unknown: counts.fetch(:unknown, 0) }
  end

  def compare(before, after, predictions = nil)
    raise ArgumentError, "Method inventories differ" unless before.keys.sort == after.keys.sort
    raise ArgumentError, "Empty method inventory" if before.empty?

    names = before.keys
    unknown, known = names.partition { |name| [before[name], after[name]].include?(:unknown) }
    fixed, free = known.partition { |name| [before[name], after[name]].include?(:fixed) }
    allowed = ->(rows) { free.select { rows[_1] == :allowed } }
    prior = allowed.call(before)
    current = allowed.call(after)
    gained = current - prior
    report = { asked: names.size, unknown: unknown.size, fixed_either: fixed.size,
               snapshots: { before: totals(before), after: totals(after) },
               became_free: fixed.count { after[_1] != :fixed },
               became_fixed: fixed.count { before[_1] != :fixed },
               common_free: free.size, before: prior.size, after: current.size,
               gained: gained.size, lost: (prior - current).size,
               limits: "Gains and losses use common free names with both verdicts only. Gem-dependent approvals excluded. Batch effects only." }
    unless predictions.nil?
      unless predictions.is_a?(Array) && predictions.uniq == predictions && (predictions - names).empty?
        raise ArgumentError, "Expected unique predictions from the original inventory"
      end
      eligible = predictions & (free - prior)
      report[:forecast] = { predicted: predictions.size, excluded: predictions.size - eligible.size,
                            hits: (eligible & gained).size, misses: (gained - eligible).size,
                            false_positives: (eligible - gained).size }
    end
    report
  end
end

if $PROGRAM_NAME == __FILE__
  abort "usage: ruby typing_impact.rb BEFORE AFTER [PREDICTIONS.json]" unless (2..3).cover?(ARGV.size)
  before, after = ARGV.take(2).map { TypingImpact.snapshot(_1) }
  predictions = JSON.parse(File.read(ARGV[2])) if ARGV[2]
  abort "Expected a JSON array" if ARGV[2] && !predictions.is_a?(Array)
  puts JSON.pretty_generate(TypingImpact.compare(before, after, predictions))
end
