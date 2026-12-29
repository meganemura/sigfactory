# frozen_string_literal: true

require_relative "local_rank"

graph = LocalRank.new
parsed = Prism.parse(<<~SHOP)
  class Shop
    def result
      x = items.map { _1 }
      y = x
      y.join
    end
    def field
      x = items.map { _1 }.join
      @name = x
      nil
    end
    def target(label); end
    def run
      x = items.map { _1 }
      target(x.join)
      nil
    end
    def unstable
      x = items.map { _1 }
      x = other if flag
      x.join
    end
    def discarded
      x = items.map { _1 }
      x.join
      nil
    end
    def shadow
      x = items.map { _1 }
      items.each { |x| @shadow = x.join }
      nil
    end
  end
SHOP
raise unless parsed.success?
graph.visit(parsed.value)
graph.bind
pair = %i[map join]
raise unless graph.edges[pair].empty?
raise unless graph.expanded[pair] == Set[[:r, "Shop", "result"], [:f, "Shop", "@name"], [:p, "Shop", "target", "label"]]
