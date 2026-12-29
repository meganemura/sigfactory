# frozen_string_literal: true

require_relative "converge"

module Chain
  class Insert < Converge
    def self.attach(original, slots)
      copy = Graph.new
      copy.rows.merge!(original.rows.transform_values(&:dup))
      slots.each do |target, source, _|
        copy.rows.fetch(target).reject! { _1.stop == :no_visible_call }
        copy.add(source, :write, stop: :no_visible_write) unless copy.rows.key?(source)
        copy.add(target, :pass, source: source,
                 requires: %i[closed_instances lookup_complete all_calls field_identity after_initialization])
      end
      copy
    end

    def self.diff(old, new_graph, decisions, targets)
      before = old.close(decisions)
      after = new_graph.close(decisions)
      gained = after.keys - before.keys
      { gained: gained.size, following: (gained - targets).size, lost: (before.keys - after.keys).size,
        changed: (before.keys & after.keys).count { before[_1].type != after[_1].type },
        barriers: (targets - after.keys).flat_map { new_graph.barriers(_1, after) }.tally }
    end

    def self.sensitivity(original, expanded, fields, targets)
      distinct = fields.each_with_index.to_h { |id, i| [id, "::Shop#{i}"] }
      uniform = fields.to_h { [_1, "::Shop"] }
      trials = [distinct, uniform].map do |seeds|
        before = original.close(seeds.slice(*original.rows.keys))
        after = expanded.close(seeds)
        extra = after.keys - before.keys - seeds.keys
        support = extra.flat_map { after.fetch(_1).decisions.to_a }.uniq
        smaller = expanded.close(seeds.slice(*support))
        raise "Lost witness" unless extra.all? { smaller[_1]&.type == after.fetch(_1).type }
        support.each do |id|
          forced = (extra & targets).any? { |target| expanded.rows.fetch(target).any? { _1.source == id } }
          raise "Missing direct requirement" unless forced
          trial = expanded.close(seeds.except(id))
          raise "Redundant witness" if extra.all? { trial[_1]&.type == after.fetch(_1).type }
        end
        { direct: (extra & targets).size, followers: (extra - targets).size, support: support.size,
          missing: (support - original.rows.keys).size,
          shapes: extra.map { after.fetch(_1).decisions.size }.tally,
          fanout: support.map { |id| extra.count { after.fetch(_1).decisions.include?(id) } }.tally }
      end
      { distinct: trials.first, uniform: trials.last }
    end

    def self.compare(original, slots, reference)
      expanded = attach(original, slots)
      targets = slots.map(&:first).uniq
      fields = slots.map { _1[1] }.uniq
      base = original.close
      decisions = reference.filter_map do |id, (status, type, _)|
        next if targets.include?(id) || base.key?(id) || !original.rows.key?(id)
        [id, type] if status == :typed && Graph.exact?(type)
      end.to_h
      { targets: targets.size, fields: fields.size, absent: (fields - original.rows.keys).size,
        unseen: targets.count { |id| original.rows.fetch(id).any? { _1.stop == :no_visible_call } },
        plain: diff(original, expanded, {}, targets), restored: diff(original, expanded, decisions, targets),
        labels: (fields & decisions.keys).size, sensitivity: sensitivity(original, expanded, fields, targets) }
    end

    def replay_routes(reference, slots = @slots)
      extended = Chain::Binding.new.initialize_mode([:branch, :short_circuit] + Combination::RULES)
      extended.defs.merge!(defs)
      extended.build
      { original: Insert.compare(graph, slots, reference),
        extended: Insert.compare(extended.bound_graph, slots, reference) }
    end
  end
end

if $PROGRAM_NAME == __FILE__
  root, project = ARGV
  scan = Chain::Insert.new.initialize_mode([:branch, :short_circuit])
  scan.scan(Prism.parse(Input.read(root)).value)
  scan.index_files(root, project)
  scan.converge(JSON.parse(File.read(File.join(project, ".sigfactory/cache/lookup-5.json"))).fetch("modules"))
  p scan.replay_routes(inventory(project))
end
