# frozen_string_literal: true

require_relative "../lean/selector_replay"

# Caller observations after replacing relation.reset.first! with record.reload.
# The observation list is supplied, not inferred from arbitrary Ruby.
module ReloadDiff
  READS = %w[immediate retained nextRead sameKey sameInstance].freeze

  def self.report(held, db, reads, lines)
    raise ArgumentError unless [held, db].compact.all? { |x| x.is_a?(Integer) && x.between?(0, 2**31 - 1) }
    raise ArgumentError unless held && (reads - READS).empty? && reads.size <= 32

    changed = reads.select do |key|
      case key
      when "retained" then db && db != held
      when "nextRead" then db.nil?
      when "sameInstance" then !db.nil?
      end
    end
    literal = ->(keys) { "([#{keys.map { ".#{_1}" }.join(",")}] : List Read)" }
    args = "#{held} #{db.nil? ? "none" : "(some #{db})"}"
    lines << "#guard #{literal.call(reads)}.filter (differs #{args}) == #{literal.call(changed)}"
    kept = reads - changed
    lines << "#guard #{literal.call(reads)}.filter (fun k => !differs #{args} k) == #{literal.call(kept)}"
    {preserved: kept, changed: changed}
  end
end

if $PROGRAM_NAME == __FILE__
  abort "usage: reload_diff.rb HELD DB_OR_missing [READ ...]" if ARGV.size < 2
  held, db, *reads = ARGV
  lines = ["import RelationFirst", "open Sigfactory.RelationFirst"]
  result = ReloadDiff.report(Integer(held), db == "missing" ? nil : Integer(db), reads.empty? ? ReloadDiff::READS : reads, lines)
  SelectorReplay.verify(lines)
  puts "Modeled reads only, relation.reset.first! versus record.reload"
  p result
end
