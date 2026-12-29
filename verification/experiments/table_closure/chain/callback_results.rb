# frozen_string_literal: true

require_relative "expression_flow"

module Chain
  class CallbackResults < ExpressionFlow
    def edge(target,kind,key,expr,requires = [])
      before = graph.rows.fetch(target,[]).size
      result = super
      if Prism::CallNode === expr
        @calls ||= {}.compare_by_identity
        graph.rows.fetch(target,[]).drop(before).each do |edge|
          @calls[edge] ||= expr if edge.stop == :complex_call
        end
      end
      result
    end

    def self.family(call)
      return :unknown unless call
      return :safe if call.safe_navigation?
      return :assignment if call.attribute_write?
      return :no_block unless call.block
      case call.name
      when :each,:each_with_index,:tap,:times,:upto,:downto then :receiver_candidate
      when :any?,:all?,:none?,:one?,:include? then :boolean_candidate
      when :map,:collect,:filter_map,:flat_map,:group_by,:index_by then :elements
      when :select,:filter,:reject,:sort_by,:find,:detect then :predicate
      when :transaction,:with_lock,:then,:yield_self then :block_value
      when :respond_to then :format
      else :other
      end
    end

    def classify_result(edges)
      calls = edges.select(&:stop).map { |e| @calls[e] }
      kinds = calls.map { |call| CallbackResults.family(call) }.uniq
      [kinds.one? ? kinds.first : :mixed,calls.map { |call| call&.block&.type }.uniq]
    end

    def self.report(data,scans)
      PaidLimits.measure(data,nil) do |keys|
        rows = data.flat_map.with_index do |(graph,ids,extra,fees,missing,kinds),i|
          paid = keys.filter_map { |j,key| key if j == i }.to_set
          model = Minimum.new(graph)
          open = (ids - missing).to_set - model.close(paid | fees | extra)
          open.filter_map do |id|
            scans[i].classify_result(graph.rows.fetch(id)) if id.start_with?("m:") && kinds[id] == :complex_call
          end
        end
        p rows.size, rows.map(&:first).tally, rows.map(&:last).tally
      end
    end
  end
end

if $PROGRAM_NAME == __FILE__
  pairs = ARGV.each_slice(2).to_a
  runs,scans = pairs.map { Chain::CallbackResults.collect_flow(*_1) }.transpose
  data = Chain::MemoSources.connect(Chain::PaidLimits.prepare(runs),runs)
  Chain::CallbackResults.report(data,scans)
end
