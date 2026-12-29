# frozen_string_literal: true

require_relative "combination"
require_relative "minimum"

module Chain
  class Budget
    def self.profile(root)
      scan = Source.new
      scan.scan(Prism.parse(Input.read(root)).value)
      graph = Combination.trial(scan.defs, Combination::RULES)
      cut = Minimum.new(graph)
      table = graph.close.slice(*cut.inputs.keys)
      reasons = cut.forced.flat_map { |id| graph.rows.fetch(id).filter_map(&:stop).uniq }
      cut.bounds.except(:decisions, :cycles).merge(
        unconditional: table.values.count { _1.requires.empty? },
        conditional: table.values.count { !_1.requires.empty? },
        review_pairs: table.values.sum { _1.requires.size },
        premise_names: table.values.flat_map { _1.requires.to_a }.uniq.size,
        barriers: reasons.tally
      )
    end

    def self.measure(roots)
      scans = roots.map do |root|
        scan = Source.new
        scan.scan(Prism.parse(Input.read(root)).value)
        scan.defs
      end
      rules = Combination::RULES
      (0..rules.size).map do |n|
        rows = rules.combination(n).map do |choice|
          counts = scans.map do |defs|
            graph = Combination.trial(defs, choice)
            cut = Minimum.new(graph).bounds
            raise "Unresolved cut" unless cut[:lower] == cut[:upper]
            [graph.close.size, cut[:structural_base], cut[:lower], cut[:following]]
          end
          typed, base, decisions, following = counts.transpose.map(&:sum)
          { rules: choice, conditional: typed, structural: base, decisions: decisions, following: following }
        end
        { most_conditional: rows.max_by { _1[:conditional] }, fewest_decisions: rows.min_by { _1[:decisions] } }
      end
    end
  end
end

if $PROGRAM_NAME == __FILE__
  abort "Supply source roots" if ARGV.empty?
  ARGV.each { |root| p Chain::Budget.profile(root) }
  Chain::Budget.measure(ARGV).each { p _1 }
end
