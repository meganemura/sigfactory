# frozen_string_literal: true

require_relative "paid_limits"
require_relative "../transitions"

module Chain
  # A product result is an opaque premise, never an unconditional fact.
  # Work only with the frozen target IDs. Keep unavailable product rows
  # distinct from product untyped and from syntactically unusable types.
  class ProductBaseline
    Proof = Data.define(:types, :decisions, :assumptions, :products)
    attr_reader :graph, :targets, :seeds, :slots, :prices, :status, :missing

    # Detached inventory rows have no binder for a signature variable.
    # Require absolute nominal names, including nested type arguments.
    def self.detached?(type) = type.match?(/(?<![:\w])[A-Z]/)

    def self.category(row)
      return :absent unless row
      kind,type = row
      return kind unless kind == :typed
      return :excluded unless String === type && !type.strip.empty?
      return :excluded if detached?(type)
      return :excluded if type.match?(/\b(?:untyped|top|Object|BasicObject|void)\b/)
      :product
    end

    def initialize(data,inventory,seed_product: true)
      original,ids,external,reviews,gaps = data
      @slots = ids.grep_v(/^m:.*#initialize$/).to_set
      @status = slots.to_h { |id| [id,self.class.category(inventory[id])] }
      @targets = slots.select { |id| status[id] == :untyped }.to_set
      @missing = gaps.to_set & targets
      @seeds = status.filter_map { |id,k| [id,inventory.fetch(id)[1]] if k == :product }.to_h
      @seeds.clear unless seed_product
      @prices = (targets - missing).to_h { |id| [id,:slot] }
      external.each { |id| prices[id] = :external }
      reviews.each { |id| prices[id] = :review }
      @graph = Graph.new
      original.rows.each do |id,edges|
        if seeds.key?(id)
          graph.add(id,:product,literal: seeds.fetch(id),requires: [:product])
        elsif edges.empty? || missing.include?(id)
          graph.add(id,:outside,stop: :unavailable)
        elsif edges.any? { |e| e.requires.include?(:free_result) || e.message }
          # Receiver availability never supplies the result of a call.
          graph.add(id,:outside,stop: :call_result)
        elsif edges.any? { |e| e.literal && !%i[oracle lookup].include?(e.kind) && !Graph.exact?(e.literal.to_s) }
          graph.add(id,:outside,stop: :placeholder)
        else
          graph.rows[id] = edges.dup
          # Price each unresolved dispatch occurrence separately. Existing
          # path gates remain mandatory and do not carry a return value.
          edges.each_with_index do |edge,index|
            next unless edge.requires.include?(:dispatch)
            next if edge.requires.include?(:fixed_definitions)
            next if edge.kind == :memo && edges.any? { |e| e.kind == :gate && e.source.start_with?("review:memo:") }
            token = "dispatch:" + JSON.generate([id,index])
            prices[token] = :review
            graph.add(token,:review,stop: :outside)
            graph.add(id,:gate,source: token)
          end
        end
      end
    end

    def requirements
      @requirements ||= begin
        all = Supports.solve(graph,prices.keys.to_set,literals: true)
        targets.to_h { |id| [id,all.fetch(id,[]).reject { |path| path.include?(id) }] }
      end
    end

    # A paid type is a variable, not an invented concrete type. Its identity
    # survives through all transfers. Review tokens carry no value.
    def replay(paid,all: false)
      known = paid.to_h do |id|
        values = prices.fetch(id) == :review ? Set.new : Set[[:decision,id]]
        [id,Proof.new(values,Set[id],Set.new,Set.new)]
      end
      loop do
        before = known.size
        graph.rows.each do |id,edges|
          next if known.key?(id) || edges.empty? || edges.any?(&:stop)
          sources = edges.filter_map(&:source).uniq
          next unless sources.all? { |k| known.key?(k) }
          values_from = edges.reject { |e| e.kind == :receiver_evidence }.filter_map(&:source).to_set
          values = edges.reject { |e| e.kind == :lookup }.filter_map(&:literal).to_set
          decisions,assumptions,products = Set.new,edges.flat_map(&:requires).to_set,Set.new
          products << id if seeds.key?(id)
          sources.each do |source|
            p = known.fetch(source)
            values.merge(p.types) if values_from.include?(source)
            decisions.merge(p.decisions)
            assumptions.merge(p.assumptions)
            products.merge(p.products)
          end
          next if values.empty?
          known[id] = Proof.new(values,decisions,assumptions,products)
        end
        break if known.size == before
      end
      return known if all
      known.slice(*(targets - paid.to_set))
    end

    def self.measure(apps,budget: 393,reserved: apps.size)
      ways = {}
      base = Set.new
      apps.each_with_index do |app,i|
        app.requirements.each do |id,paths|
          next if paths.empty?
          if paths.any?(&:empty?)
            base << [i,id]
          else
            ways[[i,id]] = paths.map { |path| path.map { |k| [i,k] }.to_set }
          end
        end
      end
      raise "A costs one per app" if budget < reserved
      selected = Set.new
      gain = 0
      unless ways.empty? || budget == reserved
        solver = Residual.new(ways)
        states = solver.ranges
        state = states[budget - reserved] || states.last
        selected = solver.selected(state)
        gain = state.gain
      end
      raise "budget" if selected.size + reserved > budget
      reached = {}
      apps.each_with_index do |app,i|
        paid = selected.filter_map { |j,k| k if j == i }
        app.replay(paid).each { |id,proof| reached[[i,id]] = proof }
      end
      expected = base | ways.filter_map do |key,paths|
        key if !selected.include?(key) && paths.any? { |path| path.subset?(selected) }
      end
      raise "proof replay" unless reached.keys.to_set == expected && reached.size == base.size + gain
      [selected,reached,base]
    end

    def self.summary(apps,budget: 393,reserved: apps.size, witness: nil)
      selected,reached,base = witness || measure(apps,budget: budget,reserved: reserved)
      masks = reached.values.map do |p|
        [!p.products.empty?,p.assumptions.include?(:fixed_definitions),p.assumptions.include?(:rbs)]
      end
      {population: apps.sum { |a| a.slots.size }, statuses: apps.flat_map { |a| a.status.values }.tally,
       prerequisites: apps.flat_map { |a| a.requirements.values.map { |paths| paths.map(&:size).min || :blocked } }.tally,
       decisions: selected.map { |i,k| apps[i].prices.fetch(k) }.tally.merge(A: reserved),
       total: reached.size, base: base.size, additional: reached.size - base.size,
       symbolic: reached.count { |_,p| p.types.any? { |v| Array === v } },
       product_A_RBS: masks.tally,
       unconditional: reached.count { |_,p| p.decisions.empty? && p.assumptions.empty? }}
    end
  end
end
