# frozen_string_literal: true

require_relative "conversion_exits"
require_relative "guard_table"
require_relative "result_guards"

module Chain
  class BooleanExits < ConversionExits
    def self.form(expr)
      return :nil if !expr || Prism::NilNode === expr
      return :boolean if Prism::TrueNode === expr || Prism::FalseNode === expr
      return :literal if %i[integer_node float_node string_node symbol_node array_node hash_node interpolated_string_node].include?(expr.type)
      return :unknown unless Prism::CallNode === expr
      return :match_index if expr.name == :=~
      return :safe if expr.safe_navigation?
      return :comparison if %i[! == != === < > >= <= !~].include?(expr.name)
      return :predicate if expr.name.to_s.end_with?("?")
      :unknown
    end

    def self.screen(node)
      kinds = exits(node).map { |expr| form(expr) }.uniq
      return unless kinds.intersect?(%i[comparison predicate match_index])
      %i[literal match_index unknown safe nil].find { |kind| kinds.include?(kind) } || :candidate
    end

    def self.report(data,pairs)
      counts = Hash.new(0)
      PaidLimits.measure(data,nil) do |chosen|
        data.each_with_index do |row,i|
          paid = chosen.filter_map { |app,id| id if i == app }.to_set
          model = Minimum.new(row.first)
          known = model.close(paid)
          targets = row[1].grep_v(/^m:.*#initialize$/).to_set - row[4] - known
          scan = new
          scan.scan(Prism.parse(Input.read(pairs[i].first)).value)
          prior = GuardTable.new(row).solve
          hits = Set.new
          scan.defs.each do |key,nodes|
            id = scan.method_id(key)
            next unless targets.include?(id) && nodes.one?
            kind = screen(nodes.first)
            next unless kind
            counts[kind] += 1
            next unless kind == :candidate
            counts[:prior] += 1 if prior.values.key?(id)
            counts[:single_exit] += 1 if ResultGuards.single_exit?(nodes.first)
            hits << id
          end
          counts[:downstream] += ((model.close(paid | hits) - hits) & targets).size
        end
      end
      p counts
    end
  end
end

if $PROGRAM_NAME == __FILE__
  pairs = ARGV.each_slice(2).to_a
  runs = pairs.map { Chain::MemoSources.gather(*_1,extend_contracts: true) }
  Chain::BooleanExits.report(Chain::MemoSources.connect(Chain::PaidLimits.prepare(runs),runs),pairs)
end
