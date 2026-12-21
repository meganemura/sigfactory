# frozen_string_literal: true

# Ranks what to work on next, over one graph or the graphs of several apps:
#
#   ruby rank.rb GRAPH.json...
#
# It prints, for each app, the untyped slots by who can free them, then the
# gaps by what closing each alone would type in every app, and the pairs
# that give more together than the sum of the two.
#
# A slot is counted once, for the whole set of gaps it reaches. Two numbers
# stand for a call behind an untyped receiver: the upper one takes its
# result as typed once the receiver is, the lower one as untyped.
#
# Boundary: every number is an estimate from the graph. A rule that closes
# a gap may still refuse a slot for a reason the rounds had not reached.
require_relative "closure"

module OpportunityRank
  # Who can close a gap. The first pattern that matches says it; a gap that
  # no pattern names is the engine's.
  #
  #   refused   the text shows a way in which the type would be wrong, or a
  #             value the text does not settle: no rule closes it as it is
  #   verify    the gap closes on a premise about code the text does not
  #             show, or a new statement about Ruby
  #   contracts a library's declared type
  SIDES = {
    refused: /\Aguard:(FILE renders before|METHOD can end before|the action \w+, which only the template|\w+ can render FILE as its layout|a template writes it too|it can be nil|a local is written again)/,
    verify: /\A(public:|guard:(a send on any object computes|a send on self computes|a call at FILE may write any|instance_variable_set at|a symbol or a string holds its name|no call the checker read reaches it|the checker could not resolve the call|an attribute writer on))/,
    contracts: /\A(contract|block):/
  }.freeze

  def self.side(gap) = SIDES.find { |_, pattern| gap.match?(pattern) }&.first || :core

  # Each untyped slot under one name: the sides it needs, or :cycle where
  # it waits for itself once every gap is closed.
  def self.classes(closure)
    whole = closure.typed(closure.gaps.values.reduce(Set.new, :|))
    closure.gaps.to_h do |slot, gaps|
      sides = gaps.reject { _1.start_with?("after:") }.to_set { side(_1) }
      kind = if !whole.include?(slot) then :cycle
             elsif sides.include?(:refused) then :refused
             elsif sides.include?(:verify) then :verify
             elsif sides == Set[:core, :contracts] then :both
             else sides.first || :core
             end
      [slot, kind]
    end
  end

  # Gaps that one rule or one contract closes: the generated relations of
  # each model answer as one, and a view helper as one over the view classes.
  VIEW = /\S*(#(?:link_to|button_to|content_tag|image_tag|form_with|render|respond_to|redirect_to|capture))\z/
  def self.theme(gap) = gap.sub(/::\w+::ActiveRecord_\w+#/, "Relation#").sub(VIEW, '*\1')

  def self.themes(closure) = closure.gaps.values.reduce(Set.new, :|).reject { _1.start_with?("after:") }.group_by { theme(_1) }

  def self.reach(closure, gaps) = [closure.typed(gaps).size, closure.typed(gaps, after: false).size]

  # The pairs whose gain together is more than the sum, over the themes of
  # every app: a pair counts what it types in each.
  def self.pairs(closures, names, limit)
    known = closures.map { [_1, themes(_1)] }
    alone = names.to_h { |name| [name, known.sum { |closure, all| closure.typed(all.fetch(name, []), after: false).size }] }
    names.combination(2).filter_map do |one, other|
      both = known.sum { |closure, all| closure.typed(all.fetch(one, []) + all.fetch(other, []), after: false).size }
      more = both - alone[one] - alone[other]
      [more, both, one, other] if more.positive?
    end.max_by(limit) { |more, both, *| [more, both] }
  end
end

if $PROGRAM_NAME == __FILE__
  abort "rank.rb GRAPH.json..." if ARGV.empty?
  apps = ARGV.to_h { [File.basename(_1, ".json"), OpportunityGraph::Closure.new(OpportunityGraph.rows(_1))] }
  apps.each { |app, closure| puts "#{app}: #{closure.needs.size} untyped, #{OpportunityRank.classes(closure).values.tally.sort_by { -_2 }.map { |kind, count| "#{kind} #{count}" }.join(", ")}" }

  table = Hash.new { |all, name| all[name] = {} }
  apps.each { |app, closure| OpportunityRank.themes(closure).each { |name, gaps| table[name][app] = OpportunityRank.reach(closure, gaps) } }
  ranked = table.sort_by { |_, row| [-row.values.sum(&:last), -row.values.sum(&:first)] }
  puts "", ["lower", "upper", *apps.keys, "gap (lower/upper alone)"].join("\t")
  ranked.first(40).each { |name, row| puts [row.values.sum(&:last), row.values.sum(&:first), *apps.keys.map { row.key?(_1) ? row[_1].reverse.join("/") : "-" }, name[0, 110]].join("\t") }
  puts "", "more\tboth\tpair"
  OpportunityRank.pairs(apps.values, ranked.first(60).map(&:first), 25).each { |more, both, one, other| puts "+#{more}\t#{both}\t#{one[0, 70]} × #{other[0, 70]}" }
end
