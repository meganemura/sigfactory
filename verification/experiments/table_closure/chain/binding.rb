# frozen_string_literal: true

require_relative "hidden"

module Chain
  class Binding < Hidden
    def self.match(params, call, expand_rest: false, positional_hash: false)
      return :complex_formals if params.block
      if expand_rest
        return :forwarded if params.keyword_rest && !params.keyword_rest.is_a?(Prism::KeywordRestParameterNode)
        return :destructuring unless params.posts.all? { Prism::RequiredParameterNode === _1 }
        names = params.compact_child_nodes.filter_map { |n| n.name if n.respond_to?(:name) }
        return :duplicate unless names.uniq.size == names.size
      elsif params.rest || params.keyword_rest || !params.posts.empty?
        return :complex_formals
      end
      return :destructuring unless params.requireds.all? { _1.is_a?(Prism::RequiredParameterNode) }
      return :complex_call if call.block || call.safe_navigation? || call.attribute_write?
      args = (call.arguments&.arguments || []).dup
      kw = {}
      if positional_hash && args.last.is_a?(Prism::KeywordHashNode) && params.keywords.empty? && !params.keyword_rest
        # Keep the keyword node opaque in the positional list. Only the
        # surrounding arguments and the arity are evidence.
        keys = args.last.elements.map do |pair|
          return :dynamic_keyword unless Prism::AssocNode === pair && Prism::SymbolNode === pair.key
          pair.key.unescaped
        end
        return :duplicate unless keys.uniq.size == keys.size
        return :hash_conversion if keys.empty?
      elsif args.last.is_a?(Prism::KeywordHashNode)
        return :hash_conversion if params.keywords.empty? && !params.keyword_rest
        args.pop.elements.each do |pair|
          return :dynamic_keyword unless pair.is_a?(Prism::AssocNode) && pair.key.is_a?(Prism::SymbolNode)
          key = pair.key.unescaped.to_sym
          return :duplicate if kw.key?(key)
          kw[key] = pair.value
        end
      end
      return :forwarded if args.any? { _1.is_a?(Prism::SplatNode) || _1.is_a?(Prism::ForwardingArgumentsNode) }
      positional = params.requireds + params.optionals
      return :arity if args.size < params.requireds.size + params.posts.size
      tail = params.posts.map(&:name).zip(args.pop(params.posts.size)).to_h
      args = args.take(positional.size) if params.rest
      return :arity unless args.size.between?(params.requireds.size, positional.size)
      return :unknown_keyword unless params.keyword_rest || (kw.keys - params.keywords.map(&:name)).empty?
      supplied = positional.map(&:name).zip(args).to_h.compact.merge(kw.slice(*params.keywords.map(&:name)))
      (positional + params.keywords).to_h do |param|
        if supplied.key?(param.name)
          [param.name, [:actual, supplied.fetch(param.name)]]
        elsif param.respond_to?(:value)
          [param.name, [:default, param.value]]
        else
          return :missing_keyword
        end
      end.merge(tail.transform_values { |arg| [:actual,arg] })
    end

    def build
      self.extended = true
      built = super
      @targets = graph.rows.select { |_, es| es.any? { _1.stop == :parameter_shape } }
      @events = Hash.new { |h, k| h[k] = [] }
      @forms = {}
      calls = Hash.new { |h, k| h[k] = [] }
      defs.each do |key, nodes|
        next unless nodes.one?
        ResponseRoute.nodes(nodes.first).grep(Prism::CallNode).each do |call|
          dest = origin(call, key)
          calls[dest] << [key, call] if dest
        end
      end
      defs.each do |key, nodes|
        next unless nodes.one? && (params = nodes.first.parameters)
        params.compact_child_nodes.each do |param|
          next unless param.respond_to?(:name) && param.name
          id = parameter_id(key, param.name)
          next unless @targets.key?(id)
          @forms[id] = param.type
          calls[key].each do |caller, call|
            result = Binding.match(params, call)
            if result.is_a?(Symbol)
              @events[id] << [result, nil, nil]
              next
            end
            kind, expr = result.fetch(param.name)
            owner = kind == :actual ? caller : key
            @rebound = ResponseRoute.nodes(defs.fetch(owner).first).filter_map do |node|
              node.name if node.class.name.match?(/LocalVariable.*(?:Write|Target)Node/)
            end.to_set
            @events[id] << [kind, expr.type, occurrences(expr, owner), key.last == "initialize"]
          end
        end
      end
      raise "Missing formal" unless @forms.keys.to_set == @targets.keys.to_set
      built
    end

    LITERALS = { nil_node: "nil", false_node: "false", true_node: "true",
                 string_node: "::String", integer_node: "::Integer", symbol_node: "::Symbol" }.freeze

    def paired(copy, reference)
      before = graph.close
      after = copy.close
      common = reference.filter_map do |id, (status, type, _)|
        next unless graph.rows.key?(id) && status == :typed && Graph.exact?(type)
        [id, type] unless before.key?(id) || after.key?(id)
      end.to_h
      effects = lambda do |seeds|
        old = graph.close(seeds, base: before).except(*before.keys, *seeds.keys)
        now = copy.close(seeds, base: after).except(*after.keys, *seeds.keys)
        raise "Changed type" if old.any? { |id, a| now[id] && now[id].type != a.type }
        [old.size, now.size, now.keys - old.keys, old.keys - now.keys - after.keys]
      end
      singles = common.map { |id, type| effects.call({ id => type }) }
      cut = Minimum.new(copy).bounds[:decisions] & Minimum.new(graph).bounds[:decisions]
      seeds = common.slice(*cut)
      prior, current, gain, lost = effects.call(seeds)
      joint = gain - singles.flat_map { _1[2] }
      answers = copy.close(seeds, base: after)
      sizes = joint.map do |id|
        support = answers.fetch(id).decisions.to_a
        subset = seeds.slice(*support)
        raise "Insufficient support" unless copy.close(subset, base: after)[id] == answers[id]
        support.each do |key|
          raise "Redundant seed" if copy.close(subset.except(key), base: after).key?(id)
        end
        support.size
      end
      { tried: singles.size, before: singles.map(&:first).tally, after: singles.map { _1[1] }.tally,
        extra: singles.sum { _1[2].size }, lost: singles.sum { _1[3].size },
        common_cut: seeds.size, prior: prior, current: current, added: gain.size, removed: lost.size,
        joint: sizes.tally, statuses: joint.map { reference.dig(_1, 0) }.tally }
    end

    def bound_graph
      copy = Graph.new
      copy.rows.merge!(graph.rows)
      @events.each do |id, events|
        next if events.empty? || events.any? { !_1[2] }
        edges = events.map do |kind, type, slots, ctor|
          needs = [:dispatch, :all_calls, :argument_binding, :lexical_self, kind]
          needs += [:ordinary_new, :constant_identity] if ctor
          literal = LITERALS[type]
          slot = slots.find { |key, roles| roles.include?(:root) && graph.rows.key?(key) }&.first
          needs << :binding_identity if slot
          needs += [:field_identity, :after_initialization] if slot&.start_with?("v:")
          Edge.new(kind, slot, literal, (slot || literal ? nil : :unknown_value), needs, nil)
        end
        copy.rows[id] = edges
      end
      copy
    end

    def replay(reference, copy = bound_graph)
      original = graph.close
      table = copy.close
      raise "Moved answer" unless original.all? { |id, answer| table[id] == answer }
      fresh = table.except(*original.keys)
      checks = fresh.map do |id, answer|
        status, type = reference[id]
        next status || :absent unless status == :typed && Graph.exact?(type)
        next :narrower if type == "bool" && %w[true false].include?(answer.type)
        type == answer.type ? :equal : :different
      end
      cut = Minimum.new(copy).bounds
      decisions = cut[:decisions].filter_map do |id|
        status, type = reference[id]
        [id, type] if status == :typed && Graph.exact?(type)
      end.to_h
      derived = copy.close(decisions).except(*decisions.keys)
      induced = derived.except(*table.keys)
      reviews = derived.keys.sum { |id| copy.rows.fetch(id).flat_map(&:requires).uniq.size }
      comparisons = derived.filter_map do |id, answer|
        status, type = reference[id]
        next unless status == :typed && Graph.exact?(type)
        next :narrower if type == "bool" && %w[true false].include?(answer.type)
        type == answer.type ? :equal : :different
      end.tally
      restored = { compared: comparisons, decisions: decisions.size, following: induced.size, reviews: reviews,
                   left: cut[:total] - derived.size - decisions.size }
      { paired: paired(copy, reference), gained: fresh.size, checks: checks.tally, reviews: fresh.values.sum { _1.requires.size },
        restored: restored, bounds: cut.except(:decisions, :cycles) }
    end

    def report
      status = @targets.keys.map do |id|
        rows = @events[id]
        next :unseen if rows.empty?
        next :rejected if rows.any? { !_1[2] }
        @hidden[@targets.fetch(id).find { _1.stop == :parameter_shape }] = rows.map { _1[2] }.reduce({}) do |acc, map|
          acc.merge(map) { |_, a, b| a | b }
        end
        rows.map(&:first).uniq.sort
      end
      events = @events.values.flatten(1)
      result = super
      { forms: @forms.values.tally, status: status.tally, events: events.map(&:first).tally,
        nil_actual: events.count { |kind, type, _| kind == :actual && type == :nil_node },
        fresh: result[:with_fresh].fetch(:parameter_shape, 0), projection: result[:projection] }
    end
  end
end

if $PROGRAM_NAME == __FILE__
  if ARGV.first == "--reference"
    ARGV.shift
    project = ARGV.fetch(0)
    ARGV.shift
  end
  ARGV.each do |root|
    scan = Chain::Binding.new.initialize_mode([:branch, :short_circuit] + Chain::Combination::RULES)
    scan.scan(Prism.parse(Input.read(root)).value)
    scan.build
    p scan.report
    p scan.replay(inventory(project)) if project
  end
end
