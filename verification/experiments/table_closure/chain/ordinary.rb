# frozen_string_literal: true

require_relative "source"
require_relative "../input"
require_relative "../transitions"

module Chain
  class Ordinary < Source
    def self.index(modules, names)
      classes = modules.keys.select { modules[_1]["class"] }
      ancestry = Hash.new(0)
      classes.each_with_index do |name, i|
        modules[name].fetch("objects", []).each { |ancestor| ancestry[ancestor] |= 1 << i }
      end
      masks = Hash.new(0)
      ancestry.each do |owner, bits|
        modules.dig(owner, "methods")&.each do |name, info|
          masks[name] |= bits if info && names.include?(name)
        end
      end
      [classes, masks]
    end

    def self.minimum(masks, target)
      sets = masks.uniq
      (1..sets.size).find { |n| sets.combination(n).any? { _1.reduce(:&) == target } }
    end

    def audit(modules, reference)
      build
      @contexts = Hash.new { |h, k| h[k] = Hash.new { |m, owner| m[owner] = Set.new } }
      profiles = Hash.new { |h, k| h[k] = Set.new }
      defs.each do |key, nodes|
        next unless nodes.one?
        body = nodes.first.body
        next unless body
        @rebound = ResponseRoute.nodes(body).filter_map do |node|
          node.name if node.class.name.match?(/LocalVariable.*(?:Write|Target)Node/)
        end.to_set
        walk = lambda do |node|
          next if [Prism::DefNode, Prism::ClassNode, Prism::ModuleNode, Prism::SingletonClassNode,
                   Prism::BlockNode, Prism::LambdaNode].any? { node.is_a?(_1) }
          if node.is_a?(Prism::CallNode) && node.receiver && !node.safe_navigation? &&
             !node.attribute_write? && (id = receiver_slot(node.receiver, key))
            profiles[id] << node.name.to_s
            @contexts[id][key] << node.name.to_s
          end
          node.compact_child_nodes.each { walk.call(_1) }
        end
        walk.call(body)
      end
      classes, masks = Ordinary.index(modules, profiles.values.flat_map(&:to_a).to_set)
      counts = Hash.new(0)
      seeds = {}
      baseline = graph.close
      profiles.each do |id, names|
        sets = names.map { masks[_1] }
        bits = sets.reduce(:&)
        width = bits.to_s(2).count("1")
        counts[:total] += 1
        counts[:multi] += 1 if names.size > 1
        case width
        when 0
          counts[sets.include?(0) ? :missing : :conflict] += 1
        when 1
          counts[:single] += 1
          yield id, names.to_a, sets, bits, classes.size if block_given?
          counts[:"minimum_#{Ordinary.minimum(sets, bits)}"] += 1
          type = "::#{classes.fetch(bits.bit_length - 1)}"
          status, label = reference[id]
          kind = if status != :typed || !Graph.exact?(label)
                   :unchecked
                 elsif label == type
                   :agree
                 else
                   :different
                 end
          counts[kind] += 1
          if graph.rows.key?(id) && !baseline.key?(id) && Graph.exact?(type) && type.match?(/\A::[A-Z]\w*(?:::[A-Z]\w*)*\z/)
            seeds[id] = type
          end
        when 2..3 then counts[:small] += 1
        else counts[:many] += 1
        end
      end
      replay(seeds, reference, counts)
    end

    def replay(seeds, reference, counts)
      baseline = graph.close
      extra = graph.close(seeds).except(*baseline.keys, *seeds.keys)
      all = graph.close(seeds)
      forced = seeds.reject { |id, type| graph.answer(id, all)&.type == type }
      remaining = seeds.keys - forced.keys
      counts[:optional] = remaining.size
      best = (0..remaining.size).lazy.flat_map { |n| remaining.combination(n).lazy }.find do |keys|
        actual = graph.close(forced.merge(seeds.slice(*keys)))
        all.all? { |id, expected| actual[id]&.type == expected.type }
      end
      counts[:minimum_decisions] = forced.size + best.size
      counts[:used] = extra.values.flat_map { _1.decisions.to_a }.uniq.size
      extra.each do |id, answer|
        status, type = reference[id]
        check = status == :typed && Graph.exact?(type) ? (type == answer.type ? :match : :mismatch) : :unverified
        counts[check] += 1
      end
      counts.merge(seeds: seeds.size, following: extra.size)
    end
  end
end

if $PROGRAM_NAME == __FILE__
  scan = Chain::Ordinary.new.initialize_mode([:branch, :short_circuit])
  scan.scan(Prism.parse(Input.read(ARGV.first)).value)
  modules = JSON.parse(File.read(File.join(ARGV.last, ".sigfactory/cache/lookup-5.json"))).fetch("modules")
  p scan.audit(modules, inventory(ARGV.last))
end
