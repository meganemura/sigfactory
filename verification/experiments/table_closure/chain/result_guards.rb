# frozen_string_literal: true

require_relative "guard_table"

module Chain
  class ResultGuards < Source
    BUILTINS = %w[::Integer ::String ::Float ::Symbol true false bool nil].freeze

    def self.single_exit?(node)
      return false unless Prism::StatementsNode === node.body && node.body.body.last
      ResponseRoute.nodes(node.body).none? do |part|
        %i[return_node def_node class_node module_node singleton_class_node
           retry_node redo_node].include?(part.type)
      end
    end

    def eligible(root,table)
      scan(Prism.parse(Input.read(root)).value)
      names = defs.filter_map { |key,list| method_id(key) if list.one? && ResultGuards.single_exit?(list.first) }.to_set
      table.guards.select do |id|
        values = table.values[id]
        names.include?(id) && values != Set["nil"] && (values-BUILTINS).empty?
      end.to_set
    end

    def self.report(data,pairs,projects)
      base,followers = PaidLimits.measure(data,nil)
      known = base | followers
      sites = Set.new
      total = 0
      data.each_with_index do |row,i|
        table = GuardTable.new(row).solve
        candidates = new.eligible(pairs[i].first,table)
        total += candidates.size
        candidates.each { |id| sites << [i,id] }
      end
      ids = data.flat_map.with_index { |row,i| row[1].grep_v(/^m:.*#initialize$/).map { |id| [i,id] } }.to_set
      masks = CohortCurve.masks(ids,projects)
      p total: total, outside: CohortCurve.counts(sites-known,masks)
    end
  end
end

if $PROGRAM_NAME == __FILE__
  pairs = ARGV.each_slice(2).to_a
  runs = pairs.map { Chain::MemoSources.gather(*_1, extend_contracts: true) }
  data = Chain::MemoSources.connect(Chain::PaidLimits.prepare(runs),runs)
  Chain::ResultGuards.report(data,pairs,pairs.map(&:last))
end
