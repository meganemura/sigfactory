# frozen_string_literal: true

require_relative "memo_sources"

module Chain
  class SharedSite < MemoSources
    def build
      @send_nodes = {}.compare_by_identity
      super
    end

    def edge(target, kind, key, expr, requires = [])
      first = graph.rows.fetch(target, []).size
      result = super
      if expr.is_a?(Prism::CallNode)
        graph.rows.fetch(target).drop(first).each do |e|
          @send_nodes[e] ||= expr if e.stop == :receiver
        end
      end
      result
    end

    def path(node, request)
      calls = [node]
      request[4].times do
        recv = calls.first.receiver
        recv = @values.fetch(recv) while substitute?(recv)
        calls.unshift(recv)
      end
      raise "Wrong send path" unless calls.map { _1.name.to_s } == request.last
      calls
    end

    def matches(raw, graph, demands)
      index = defs.keys.group_by(&:last)
      by_target = Hash.new { |h,k| h[k] = Set.new }
      demands.each do |id, requests|
        edges = graph.rows.fetch(id).select { _1.stop == :receiver }
        edges.zip(requests).each_with_index do |(edge,request),i|
          next unless request.first
          fees = PathPrice.keys(id,i,request,false)
          path(@send_nodes.fetch(edge),request).zip(fees).each do |call,fee|
            next if call.name == :new
            index.fetch(call.name.to_s, []).each do |key|
              nodes = defs.fetch(key)
              next unless nodes.one? && (params = nodes.first.parameters)
              mapping = Binding.match(params,call)
              next unless mapping.is_a?(Hash)
              mapping.each_key do |name|
                target = parameter_id(key,name)
                stops = raw.rows.fetch(target,[]).filter_map(&:stop).uniq
                next unless stops.one? && %i[no_visible_call parameter_shape].include?(stops.first)
                by_target[target] << fee
              end
            end
          end
        end
      end
      by_target
    end

    def self.trials(pairs)
      links = []
      runs = pairs.map do |pair|
        gather(*pair, extend_contracts: true) { |scan,*args| links << scan.matches(*args) }
      end
      data = connect(PaidLimits.prepare(runs),runs)
      p targets: links.sum(&:size), occurrences: links.sum { _1.values.reduce(Set.new,:|).size },
        unique: links.sum { |h| h.values.count(&:one?) }
      free = data.zip(links).map do |row, matches|
        [*row.take(5), matches.keys.to_h { |id| [id,:candidate] }]
      end
      [data, { baseline: PaidLimits.measure(data,nil), free: PaidLimits.measure(free,:candidate) }]
    end
  end
end

if $PROGRAM_NAME == __FILE__
  pairs = ARGV.each_slice(2).to_a
  data, rows = Chain::SharedSite.trials(pairs)
  Chain::PaidLimits.report(data, rows, pairs.map(&:last))
end
