# frozen_string_literal: true

require_relative "producer_links"
require_relative "paid_limits"

module Chain
  class PaidFormal < PathPrice
    include FormalRead

    def build
      @reads = {}.compare_by_identity
      super
    end

    def edge(target, kind, key, expr, requires = [])
      first = graph.rows.fetch(target, []).size
      result = super
      graph.rows.fetch(target).drop(first).each do |edge|
        next unless edge.stop == :local_binding && !@reads.key?(edge)
        @reads[edge] = formal(expr, key)
      end
      result
    end

    def link(g)
      links = {}.compare_by_identity
      @reads.each do |edge, source|
        next unless source && g.rows.key?(source)
        links[edge] = [:formal, source, [:lexical_binding, :no_hidden_write]]
      end
      ProducerLinks.apply(g, links, [:formal])
    end

    def self.gather(root, project)
      extract(root, project) do |scan, graph, missing, ids, extra, demands|
        linked = scan.link(graph)
        raw = InputCut.project(linked, ids, extra, demands)
        [raw, nil, linked, ids, extra, demands, missing]
      end
    end
  end
end

if $PROGRAM_NAME == __FILE__
  pairs = ARGV.each_slice(2).to_a
  data = Chain::PaidLimits.prepare(pairs.map { Chain::PaidFormal.gather(*_1) })
  Chain::PaidLimits.report(data, { formal: Chain::PaidLimits.measure(data, nil) }, pairs.map(&:last))
end
