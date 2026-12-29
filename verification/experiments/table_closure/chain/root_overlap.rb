# frozen_string_literal: true

require_relative "allocation_pool"

module Chain
  class RootOverlap
    def self.family(request)
      syntax = request[2]
      return :literal if AllocationPool::LITERALS.key?(syntax)
      case syntax
      when :call_node then :send
      when :local_variable_read_node,:it_local_variable_read_node then :local
      when :constant_read_node,:constant_path_node then :constant
      else :expression
      end
    end

    def self.groups(row,run)
      g,ids,_,fees,missing,kinds = row
      (ids-missing).filter_map do |id|
        next unless kinds[id]
        edges = g.rows.fetch(id,[])
        next unless edges.any? { |e| fees.include?(e.source) }
        requests = run[5].fetch(id,[])
        roots = requests.reject(&:first)
        stops = edges.count { |e| e.stop == :receiver }
        raise "Root mismatch" unless stops == roots.size
        paired = roots.size == requests.size && roots.any?
        families = roots.map { |r| family(r) }.uniq
        group = if roots.empty? then :unavailable
                elsif families.one? then families.first
                else :mixed
                end
        [id,[group,paired,requests.size]]
      end.to_h
    end

    def self.report(data,runs)
      cells = data.zip(runs).flat_map { |row,run| groups(row,run).values }
      p cells.size,cells.map { |group,paired,n| [group,paired,n == 1] }.tally
    end
  end
end
if $PROGRAM_NAME == __FILE__
  pairs = ARGV.each_slice(2).to_a
  runs = pairs.map { Chain::MemoSources.gather(*_1, extend_contracts: true) }
  data = Chain::MemoSources.connect(Chain::PaidLimits.prepare(runs),runs)
  Chain::RootOverlap.report(data,runs)
end
