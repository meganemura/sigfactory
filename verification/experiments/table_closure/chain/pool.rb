# frozen_string_literal: true

require_relative "readers"

module Chain
  class Pool < Readers
    def self.shared(graph, modules, fields)
      missing = fields.reject { |id| graph.rows.fetch(id, []).any? { _1.stop != :no_visible_write } }
      groups = Lineage.group(graph, modules, missing)
      groups.select { |_, names| names.size > 1 }.flat_map do |writers, names|
        names.map { |id| [id, writers] }
      end.to_h
    end

    def contexts(modules, found)
      children = Hash.new { |h, k| h[k] = Set.new }
      modules.each do |name, info|
        next unless info["class"]
        info.fetch("objects", []).each { children["::#{_1}"] << name }
      end
      result = {}
      found.each do |id, methods|
        name = id.split("@", 2).last
        methods.tally.each do |key, n|
          rows = children[key.first].filter_map do |klass|
            kind, owner, info = FieldLookup.first(modules, [klass, false, key.last])
            overridden = owner && owner != key
            verified = !overridden && kind == :app && info[2] == key.last
            slot = field(["::#{klass}"], "@#{name}")
            [slot, overridden ? :override : verified, Lineage.writers(graph, modules, slot)]
          end
          result[[id, key]] = [n, rows]
        end
      end
      result
    end

    def self.pool(rows, prior)
      return :no_receiver if rows.empty?
      return :uncertain if rows.any? { !_1[1] }
      return :no_writer if rows.any? { _1.last.empty? }
      union = rows.flat_map(&:last).uniq
      return :expanded unless (union - prior).empty?
      return :subset unless (prior - union).empty?
      :same
    end

    def audit_pool(modules)
      build
      found = reads
      lexical = Pool.shared(graph, modules, found.keys)
      rows = contexts(modules, found)
      projected = rows.values.flat_map(&:last).select do |id, known, _|
        known == true && id.delete_prefix("v:::").split("@", 2).first.match?(/\A[A-Z]\w*(?:::[A-Z]\w*)*\z/)
      end
      shared = Pool.shared(graph, modules, projected.map(&:first).uniq)
      sets = { lexical: {}, contextual: {} }
      rows.each do |pair, (weight, cases)|
        id = pair.first
        sets[:lexical][pair] = [weight, cases, lexical[id]] if lexical.key?(id)
        prior = cases.select { |slot, known, _| known == true && shared.key?(slot) }.flat_map(&:last).uniq
        sets[:contextual][pair] = [weight, cases, prior] unless prior.empty?
      end
      yield sets if block_given?
      sets.transform_values do |selected|
        counts = Hash.new(0)
        broad = Set.new
        before = Set.new
        after = Set.new
        selected.each_value do |weight, cases, prior|
          direct = cases.reject { _1[1] == :override }
          counts[Pool.pool(direct, prior)] += weight
          broad.merge(cases.flat_map(&:last))
          counts[:extra_under_override] += weight unless (cases.flat_map(&:last) - direct.flat_map(&:last)).empty?
          before.merge(prior)
          after.merge(direct.flat_map(&:last))
        end
        counts.merge(prior: before.size, union: after.size, added: (after - before).size, broad: broad.size)
      end
    end
  end
end

if $PROGRAM_NAME == __FILE__
  scan = Chain::Pool.new.initialize_mode([:branch, :short_circuit])
  scan.scan(Prism.parse(Input.read(ARGV.first)).value)
  modules = JSON.parse(File.read(File.join(ARGV.last, ".sigfactory/cache/lookup-5.json"))).fetch("modules")
  p scan.audit_pool(modules)
end
