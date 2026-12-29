# frozen_string_literal: true

require_relative "config_control"
require_relative "source_slots"
require_relative "withdrawal"

module ControlReport
  module_function

  def check_pair(first, second)
    reads = [first, second].map { Sigfactory::Plain.withdrawn(_1) }
    raise "Changed withdrawal" unless reads.first == reads.last && reads.first.map(&:last) == GammaSplit.hypotheses
    changed = first.lines.zip(second.lines).reject { |x, y| x == y }
    raise "Unexpected config edits" unless first.lines.size == second.lines.size && changed.size == 2 &&
      changed.all? { |x, y| x.gsub(/\bERB\b/) { '\x45RB' } == y }
    reads.first.size
  end

  def compare(original, raw, paired, lexical)
    (original.keys | raw.keys | paired.keys).sort.map do |key|
      answers = [original, raw, paired].map { _1.fetch(key, [:absent]) }
      prior, before, after = answers
      { id: key, lexical: lexical.key?(key), original: prior, raw: before, paired: after,
        matches_original: prior == after && prior.first == :typed,
        changed_in_pair: before != after, shape: Withdrawal.shape(after) }
    end
  end
end

if $PROGRAM_NAME == __FILE__
  root, output = ARGV
  original, raw, paired = %w[testproject testgamma configpair].map { File.join(root, _1) }
  count = ControlReport.check_pair(*[raw, paired].map { File.read(File.join(_1, GammaSplit::CONFIG)) })
  scan = SourceSlots.new
  scan.scan(original)
  rows = ControlReport.compare(*[original, raw, paired].map { inventory(_1) }, scan.sites)
  p obligations: count, union: rows.size, changed: rows.count { _1[:changed_in_pair] }
  [rows, rows.select { _1[:lexical] }].each do |group|
    matched = group.select { _1[:matches_original] && _1[:shape] == :specified }
    restored = matched.select { _1[:changed_in_pair] }
    p population: group.size, matching: matched.map { _1[:id][0] }.tally, restored: restored.map { _1[:id][0] }.tally
  end
  File.open(output, File::WRONLY | File::CREAT | File::EXCL, 0600) { _1.puts JSON.generate(rows) }
end
