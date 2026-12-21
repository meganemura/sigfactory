# frozen_string_literal: true

# Compares graphs of one app by the slots they type, never by counts alone:
#
#   ruby compare.rb BEFORE.json AFTER.json         gained, lost, and changed
#   ruby compare.rb BASE.json B.json C.json BOTH.json   what two changes give
#       together that neither gives alone: D - B - C + A
#
# Boundary: the four runs must share the app, its revision, the code, and
# every other setting. It cannot see that they do not.
require "json"
require "set"

module OpportunityCompare
  def self.read(path) = JSON.parse(File.read(path)).fetch("slots").to_h { [_1.fetch("slot"), _1["type"]] }

  def self.pair(before, after)
    { gained: after.select { |slot, type| type && !before[slot] }, lost: before.select { |slot, type| type && !after[slot] },
      changed: before.select { |slot, type| type && after[slot] && after[slot] != type }.to_h { |slot, type| [slot, [type, after[slot]]] } }
  end

  def self.joint(base, one, other, both)
    typed = [base, one, other, both].map { |each| each.count { |_, type| type } }
    gained = [one, other, both].map { pair(base, _1)[:gained].keys.to_set }
    { typed:, gained: gained.map(&:size), overlap: (gained[0] & gained[1]).size, only_together: (gained[2] - gained[0] - gained[1]).to_a.sort,
      missing_together: ((gained[0] | gained[1]) - gained[2]).to_a.sort, interaction: typed[3] - typed[1] - typed[2] + typed[0] }
  end
end

if $PROGRAM_NAME == __FILE__
  graphs = ARGV.map { OpportunityCompare.read(_1) }
  case graphs.size
  when 2
    OpportunityCompare.pair(*graphs).each { |kind, slots| puts "#{kind} #{slots.size}", slots.map { |slot, type| "  #{slot}: #{Array(type).join(" => ")}" } }
  when 4
    OpportunityCompare.joint(*graphs).each { |name, value| puts "#{name}: #{value.is_a?(Array) ? value.join(", ") : value}" }
  else abort "compare.rb BEFORE AFTER, or BASE B C BOTH"
  end
end
