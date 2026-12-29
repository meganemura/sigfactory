# frozen_string_literal: true

require_relative "access"
require_relative "demand"

module Chain
  class AccessDemand < Access
    def self.minimum(masks, initial, target)
      unique = masks.uniq
      (0..unique.size).each do |n|
        return n if unique.combination(n).any? { |xs| xs.reduce(initial, :&) == target }
      end
      raise "Unattainable mask"
    end

    def audit(modules, open_writers: false, allow_nil: false)
      basic = Source.new.initialize_mode(@enabled)
      basic.defs.merge!(defs)
      original = basic.build.rows.keys.to_set
      expand
      if open_writers
        generated.each_value do |role, _, key|
          graph.add(parameter_id(key, :value), :pass, stop: :outside_writer) if role == :writer
        end
      end
      puzzle = Puzzle.new(graph, extra: defs.keys.map(&:first).uniq)
      readers = generated.select { |_, v| v.first == :reader }.keys
      before = Demand.new(puzzle, demands.except(*readers), modules)
      counts = Hash.new(0)
      before.components.each do |row|
        ids = row[:ids]
        touched = ids & readers
        names = touched.flat_map { demands.fetch(_1, []).to_a }.uniq
        next if names.empty?
        counts[:components] += 1
        counts[:readers] += touched.count { demands.key?(_1) }
        counts[:names] += names.size
        counts[:old_conflict] += 1 if row[:narrowed].zero?
        masks = names.map { before.mask(_1) | (allow_nil ? puzzle.mask("nil") : 0) }
        target = masks.reduce(row[:narrowed], :&)
        counts[:minimum] += AccessDemand.minimum(masks, row[:narrowed], target)
        next if target == row[:narrowed]
        if target.zero?
          counts[:new_conflict] += 1
          next
        end
        counts[:changed] += 1
        counts[:singleton_components] += 1 if puzzle.width(target) == 1
        fields = touched.map { generated.fetch(_1)[1] }
        ids.each do |id|
          next unless original.include?(id)
          counts[:slots] += 1
          counts[fields.include?(id) ? :direct_field : :indirect] += 1
          counts[:removed] += puzzle.width(row[:narrowed]) - puzzle.width(target)
        end
      end
      counts
    end
  end
end

if $PROGRAM_NAME == __FILE__
  scan = Chain::AccessDemand.new.initialize_mode([:branch, :short_circuit])
  scan.scan(Prism.parse(Input.read(ARGV.first)).value)
  modules = JSON.parse(File.read(File.join(ARGV.fetch(1), ".sigfactory/cache/lookup-5.json"))).fetch("modules")
  p scan.audit(modules, open_writers: ARGV.include?("open"), allow_nil: ARGV.include?("optional"))
end
