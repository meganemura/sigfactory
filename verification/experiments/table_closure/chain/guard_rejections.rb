# frozen_string_literal: true

require_relative "normal_arms"

module Chain
  class GuardRejections
    def self.risk(values,tail)
      allowed = values.include?("bool") ? values | %w[true false] : values
      left = NormalArms.tags(tail.left)
      rejected = (left & NormalArms::FALSEY) - allowed
      return :no_falsey_gap if rejected.empty?
      rejected.size == 2 ? :both : rejected.first.to_sym
    end

    def self.report(data,pairs)
      rows = data.flat_map.with_index do |row,i|
        table = GuardTable.new(row).solve
        scan = ResultGuards.new
        eligible = scan.eligible(pairs[i].first,table)
        scan.defs.filter_map do |key,nodes|
          id = scan.method_id(key)
          next unless eligible.include?(id)
          tail = nodes.first.body.body.last
          values = table.values[id]
          if Prism::AndNode === tail
            [:left,risk(values,tail)]
          else
            allowed = values.include?("bool") ? values | %w[true false] : values
            [tail.type,((NormalArms.tags(tail) & NormalArms::FALSEY)-allowed).to_a.sort]
          end
        end
      end
      p rows.tally
    end
  end
end
if $PROGRAM_NAME == __FILE__
  pairs = ARGV.each_slice(2).to_a
  runs = pairs.map { Chain::MemoSources.gather(*_1, extend_contracts: true) }
  data = Chain::MemoSources.connect(Chain::PaidLimits.prepare(runs),runs)
  Chain::GuardRejections.report(data,pairs)
end
