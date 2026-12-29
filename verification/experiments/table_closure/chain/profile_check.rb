# frozen_string_literal: true

require_relative "requirements"
require_relative "../transitions"

module Chain
  module ProfileCheck
    module_function

    # Only count broad source scopes. Never use a caller observation as
    # evidence of the type of its argument.
    def blockers(profiles, inventory, project)
      data = Slots.without_db(JSON.parse(File.read(File.join(project, ".sigfactory/results.json"))), project)
      rows = %w[methods parameters variables].flat_map { data.fetch(_1) }
      reasons = Slots.slots(data).zip(rows).to_h { |slot, row| [Slots.id(slot), row["reason"]] }
      open = profiles.filter_map do |id, (category, _, calls)|
        next unless [:only_send, :mixed].include?(category) && inventory.dig(id, 0) == :untyped
        scope = case reasons[id].to_s
                when %r{\Athe value passed at app/} then :application
                when %r{\Athe value passed at test/} then :test
                when /\Athe value passed at / then :outside
                else :other
                end
        [scope, category == :only_send && calls.all? { _1.last.zero? }]
      end
      { all: open.map(&:first).tally, simple: open.select(&:last).map(&:first).tally }
    end

    def population(profiles, inventory)
      rows = profiles.filter_map do |id, (category, _, calls)|
        next unless [:only_send, :mixed].include?(category)
        [inventory.dig(id, 0) || :absent, category, calls]
      end
      existing = rows.filter_map { |status, _, profile| profile if status == :interface }.to_set
      open = rows.select { _1.first == :untyped }
      { statuses: rows.map(&:first).tally, untyped: open.map { _1[1] }.tally,
        matching: open.count { existing.include?(_1.last) },
        shared: open.map(&:last).tally.values.select { _1 > 1 }.sum,
        simple: open.count { |_, k, calls| k == :only_send && calls.all? { _1.last.zero? } },
        distinct: open.map(&:last).uniq.size }
    end

    def labelled(profiles, inventory)
      profiles.filter_map do |id, (category, _, calls)|
        next unless [:only_send, :mixed].include?(category)
        status, type = inventory[id]
        next unless status == :typed && Graph.exact?(type)
        [category, calls, type]
      end
    end

    def measure(rows)
      groups = rows.group_by { _1[1] }.values.select { _1.size > 1 }
      checks = groups.flat_map do |items|
        items.each_index.map do |i|
          peers = items.map(&:last)
          expected = peers.delete_at(i)
          next :ambiguous unless peers.uniq.one?
          peers.first == expected ? :agree : :different
        end
      end
      { labelled: rows.size, comparable: groups.size,
        mixed_tags: groups.count { _1.map(&:last).uniq.size > 1 }, checks: checks.tally }
    end
  end
end

if $PROGRAM_NAME == __FILE__
  combined = []
  ARGV.each_slice(2) do |root, project|
    scan = Chain::Requirements.new.initialize_mode([:branch, :short_circuit])
    scan.scan(Prism.parse(Input.read(root)).value)
    scan.build
    reference = inventory(project)
    profiles = scan.profiles
    p Chain::ProfileCheck.population(profiles, reference)
    p Chain::ProfileCheck.blockers(profiles, reference, project)
    rows = Chain::ProfileCheck.labelled(profiles, reference)
    combined.concat(rows)
    p Chain::ProfileCheck.measure(rows)
  end
  p combined: Chain::ProfileCheck.measure(combined),
    only: Chain::ProfileCheck.measure(combined.select { _1.first == :only_send })
end
