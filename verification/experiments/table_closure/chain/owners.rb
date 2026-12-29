# frozen_string_literal: true

require_relative "unions"
require_relative "cover"

module Chain
  # Enumerate first instance-method entries in a frozen class inventory.
  # A missing entry is not evidence that the send cannot succeed.
  class Owners
    attr_reader :families, :incomplete, :receivers

    def initialize(modules, names)
      @tables = []
      @families = names.to_h { [_1, Set.new] }
      @incomplete = Hash.new(0)
      @receivers = Hash.new(0)
      relevant = modules.transform_values do |info|
        info["methods"]&.keys&.select { families.key?(_1) }
      end
      modules.each_value do |info|
        next unless info["class"]
        seen = Set.new
        table = {}
        @tables << table
        chain = info["objects"]
        if !chain || chain.empty?
          names.each { incomplete[_1] += 1 }
          next
        end
        chain.each do |owner|
          entries = relevant[owner]
          unless entries
            names.each { incomplete[_1] += 1 unless seen.include?(_1) }
            break
          end
          entries.each do |name|
            next unless seen.add?(name)
            families.fetch(name) << owner
            table[name] = owner
            receivers[name] += 1
          end
        end
      end
    end

    def bucket(name)
      return :unknown_chain if incomplete[name].positive?
      case families.fetch(name).size
      when 0 then :absent
      when 1 then :single
      when 2..4 then :few
      else :many
      end
    end

    def compare(calls, profiles)
      restricted = 0
      edges = calls.to_h do |key, name|
        needs = profiles.fetch(key)
        owners = if (needs + [name]).any? { incomplete[_1].positive? }
                   []
                 elsif needs.empty?
                   families.fetch(name)
                 else
                   @tables.filter_map { |t| t[name] if needs.all? { t.key?(_1) } }.uniq
                 end
        restricted += 1 if owners.size < families.fetch(name).size
        [key, owners.map { |owner| [owner, name] }]
      end
      result = Cover.new(edges).solve
      { narrowed: restricted, forced: result[:forced].size, direct: result[:direct].size,
        shared: result[:bodies].size, cost: result[:direct].size + result[:bodies].size }
    end

    def report(calls, rows)
      groups = calls.values.tally
      counts = groups.keys.to_h { |name| [name, families.fetch(name).size] }
      total = counts.values.sum
      single = calls.select { |_, name| bucket(name) == :single }
      cheaper = calls.select { |_, name| counts.fetch(name).between?(1, groups[name] - 1) }
      { keys: calls.size, names: groups.size, breakdown: calls.values.map { bucket(_1) }.tally,
        owners: total, single_names: single.values.uniq.size,
        single_targets: rows.values.count { |keys, _| keys.all? { single.key?(_1) } },
        cheaper_keys: cheaper.size, cheaper_entries: cheaper.values.uniq.sum { counts.fetch(_1) },
        cheaper_targets: rows.values.count { |keys, _| keys.all? { cheaper.key?(_1) } } }
    end
  end
end

if $PROGRAM_NAME == __FILE__
  require_relative "../input"
  root, project = ARGV
  scan = Chain::Contracts.new(:origin).initialize_mode([:branch, :short_circuit])
  scan.scan(Prism.parse(Input.read(root)).value)
  scan.build
  rows = Chain::Unions.new(scan).rows
  used = rows.values.reduce(Set.new) { |set, (keys, _)| set | keys }
  calls = scan.contracts.filter_map do |sig, entries|
    id = entries.first.first
    [id, sig.first.to_s] if used.include?(id)
  end.to_h
  modules = JSON.parse(File.read(File.join(project, ".sigfactory/cache/lookup-5.json"))).fetch("modules")
  profiles = scan.contracts.filter_map do |sig, entries|
    id = entries.first.first
    next unless used.include?(id)
    [id, scan.demands.fetch(sig.last, []).map(&:to_s).uniq - [calls.fetch(id)]]
  end.to_h
  names = calls.values | profiles.values.flatten
  index = Chain::Owners.new(modules, names)
  p index.report(calls, rows)
  p ordinary: index.compare(calls, profiles.transform_values { [] }), uniform: index.compare(calls, profiles)
end
