# frozen_string_literal: true

require_relative "external_inputs"

module Chain
  class CohortCurve
    def self.actions(controllers, modules)
      controllers.each_with_object(Set.new) do |controller, out|
        owner = controller.fetch("name")
        ancestors = modules.dig(owner.delete_prefix("::"), "objects")
        next unless ancestors&.include?("ActionController::Metal")
        controller.fetch("actions").each { |action| out << "m:#{owner}##{action}" }
      end
    end

    def self.masks(ids, projects)
      excluded = Set.new
      untyped = Set.new
      projects.each_with_index do |root, i|
        dir = File.join(root, ".sigfactory")
        controllers = JSON.parse(File.read(File.join(dir, "facts.json"))).fetch("controllers")
        modules = JSON.parse(File.read(File.join(dir, "cache/lookup-5.json"))).fetch("modules")
        actions(controllers, modules).each { |id| excluded << [i, id] }
        inventory(root).each { |id, row| untyped << [i, id] if row.first == :untyped }
      end
      [ids, ids - excluded, ids & untyped]
    end

    def self.counts(keys, masks) = masks.map { |mask| (keys & mask).size }

    def self.measure(runs, projects, expanded: false)
      f = Choices.new
      ids = Set.new
      base = Set.new
      runs.each_with_index do |run, i|
        graph, missing, original, extra = expanded ? run : ExternalInputs.expand(*run)
        f.add(i, graph, missing, original, writers: false, literals: true, additional: extra)
        targets = original.grep_v(/^m:.*#initialize$/)
        targets.each { |id| ids << [i, id] }
        ((Replay.evaluate(graph, []).keys & targets) - missing).each { |id| base << [i, id] }
      end
      exact, _, picks = f.curves
      raise "Population mismatch" unless f.population == ids.size && f.baseline == base.size
      masks = self.masks(ids, projects)
      warn({ population: counts(ids, masks), baseline: counts(base, masks) }.inspect)
      puts "k,all,without_action_returns,product_untyped"
      picks.each_with_index do |choice, k|
        selected = choice.to_set
        reached = f.ways.filter_map do |id, paths|
          id if !selected.include?(id) && paths.any? { _1.subset?(selected) }
        end.to_set
        raise "Audit changed gain" unless reached.size == exact[k] && reached.disjoint?(base)
        warn({ k: k, direct: counts(selected, masks), external: (selected - ids).size }.inspect) if k == ids.size / 10
        puts [k, *counts(reached, masks)].join(",")
      end
    end
  end
end

if $PROGRAM_NAME == __FILE__
  pairs = ARGV.each_slice(2).to_a
  runs = pairs.map { Chain::ExternalInputs.load(*_1) }
  Chain::CohortCurve.measure(runs, pairs.map(&:last))
end
