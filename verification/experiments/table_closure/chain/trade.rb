# frozen_string_literal: true

require_relative "reviews"

module Chain
  class Trade < Reviews
    # Check the two guards and literal fallback only. Runtime dispatch
    # and preservation of the two argument objects remain assumptions.
    def self.fallback?(source)
      parsed = Prism.parse(source)
      return false unless parsed.success?
      methods = ResponseRoute.nodes(parsed.value).grep(Prism::DefNode)
      helpers = methods.select { _1.name == :_extract_redirect_to_status }
      return false unless helpers.one?
      method = helpers.first
      return false if method.receiver || method.parameters&.slice != "options, response_options"
      first = single(method.body)
      return false unless first.is_a?(Prism::IfNode)
      return false unless first.predicate.slice == "options.is_a?(Hash) && options.key?(:status)"
      second = first.subsequent
      return false unless second.is_a?(Prism::IfNode) && second.predicate.slice == "response_options.key?(:status)"
      last = second.subsequent
      return false unless last.is_a?(Prism::ElseNode)
      value = single(last.statements)
      value.is_a?(Prism::IntegerNode) && value.value == 302
    end

    def self.single(node)
      node.body.first if node.is_a?(Prism::StatementsNode) && node.body.one?
    end

    def snapshot(current, reference)
      Retain.new(graph, current, reference).measure do |decisions, derived|
        return [decisions, derived]
      end
      raise "No feasible replay"
    end

    def costs(expanded, after, id, verified)
      requires = after.rows.fetch(id).flat_map(&:requires).uniq
      fees = Set.new
      local = (requires - SHARED - LOCAL).size
      return [local, fees] unless requires.include?(:controller_lookup)
      calls = expanded.rows.fetch(id).filter_map { @calls[_1] }.uniq
      calls.each do |call|
        next if call.receiver || !%i[redirect_to head].include?(call.name)
        SHARED.each { fees << [call.name, _1] }
        local += 1
        next if call.name == :head
        if verified && Reviews.status(call) == :default
          fees << :ordinary_options
        else
          local += 1
        end
      end
      [local, fees]
    end

    # A state is the number of restored decisions and the set of
    # shared obligations already charged. Keep the cheapest witness.
    def self.plans(costs, choices)
      states = { [0, Set.new] => [0, []] }
      costs.each do |id, (local, fees)|
        following = {}
        states.each do |(count, paid), (price, ids)|
          variants = [[[count, paid | fees], [price + local, ids]]]
          variants << [[count + 1, paid], [price, ids + [id]]] if choices.key?(id)
          variants.each do |key, value|
            following[key] = value if !following.key?(key) || following[key].first > value.first
          end
        end
        states = following
      end
      states.map { |(n, paid), (price, ids)| [n, price + paid.size, ids] }
            .group_by(&:first).values.map { _1.min_by { |_, price, _| price } }
    end

    def compare_costs(reference, source)
      expanded = exits
      before = Recursive.reduce(prune(expanded))
      after = model(expanded, reference)
      old, = snapshot(before, reference)
      fixed, derived = snapshot(after, reference)
      choices = old.select { |id, type| derived[id]&.type == type }
      verified = Trade.fallback?(source)
      costs = derived.keys.to_h { |id| [id, costs(expanded, after, id, verified)] }
      expected = derived.transform_values(&:type).merge(fixed)
      frontier = Trade.plans(costs, choices)
      frontier.each do |_, _, ids|
        replay = after.close(fixed.merge(choices.slice(*ids)))
        raise "Moved labels" unless replay.transform_values(&:type) == expected
      end
      { verified: verified, fixed: fixed.size, optional: choices.size, labels: expected.size,
        endpoints: [frontier.first[1], frontier.last[1]],
        weights: [1, 3, 5, 6, 7, 10].to_h do |weight|
          n, price, = frontier.min_by { |k, cost, _| [weight * k + cost, k] }
          [weight, [fixed.size + n, price]]
        end }
    end
  end
end

if $PROGRAM_NAME == __FILE__
  scan = Chain::Trade.new.initialize_mode([:branch, :short_circuit] + Chain::Combination::RULES)
  scan.scan(Prism.parse(Input.read(ARGV.first)).value)
  scan.build
  p scan.compare_costs(inventory(ARGV[1]), File.read(ARGV.fetch(2)))
end
