# frozen_string_literal: true

require "digest"
require_relative "prepaid"

module Chain
  class SharedGems
    def self.identity(token, modules, root, cross_runtime: false)
      owner, arity = JSON.parse(token.delete_prefix("external:"))
      status, lookup, info = FieldLookup.first(modules, owner)
      return unless status == :gem && lookup == owner && info[2] == owner.last
      path, line = info
      return unless path.start_with?("/runbox/gems/") && line.is_a?(Integer)
      relative = path.delete_prefix("/runbox/gems/")
      file = File.join(root, relative)
      return unless File.file?(file) && File.realpath(file).start_with?(File.realpath(root) + "/")
      relative = relative.sub(%r{\Aruby/[^/]+/}, "") if cross_runtime
      [owner, arity, relative, line, Digest::SHA256.file(file).hexdigest]
    end

    def self.mapping(runs, projects, cross_runtime: false)
      groups = Hash.new { |h,k| h[k] = [] }
      runs.each_with_index do |run, i|
        project = projects.fetch(i)
        modules = JSON.parse(File.read(File.join(project, ".sigfactory/cache/lookup-5.json"))).fetch("modules")
        root = File.expand_path("../gems", project)
        run[3].each do |token|
          key = identity(token, modules, root, cross_runtime: cross_runtime)
          groups[key] << [i, token] if key
        end
      end
      groups.values.flat_map { |ids| ids.map { |id| [id, ids.first] } }.to_h
    end

    def self.merge(paths, mapping)
      paths.transform_values do |sets|
        Supports.minimal(sets.map { |set| set.map { |id| mapping.fetch(id, id) }.to_set })
      end
    end
  end
end

module Chain
  class SharedGems
    def self.report(runs, projects)
      model = Prepaid.new(runs)
      fixed = model.covered(Set.new)
      [false, true].each do |cross|
        map = mapping(runs, projects, cross_runtime: cross)
        paths = merge(model.frontier.ways, map)
        solver = ReceiverCeiling.new(paths)
        curve = solver.ranges
        goal = (model.frontier.population * 2.0 / 5).round
        threshold = curve.index { _1.gain >= goal }
        p cross_runtime: cross, matched: map.size, multiplicities: map.values.tally.values.tally,
          minimum: threshold, saturation: curve.index(curve.last)
        [2, 10, 42, 100, 393, threshold&.pred, threshold, curve.index(curve.last)].compact.uniq.each do |k|
          state = curve[k] || curve.last
          chosen = solver.selected(state)
          expanded = chosen | map.filter_map { |id, rep| id if chosen.include?(rep) }
          actual = model.covered(expanded) - fixed
          expected = paths.filter_map do |id, sets|
            id if !chosen.include?(id) && sets.any? { _1.subset?(chosen) }
          end.to_set
          raise "Shared replay mismatch" unless chosen.size <= k && actual == expected && actual.size == state.gain
          p budget: k, followers: state.gain, saved: expanded.size - chosen.size
        end
      end
    end
  end
end

if $PROGRAM_NAME == __FILE__
  runs = ARGV.each_slice(2).map { Chain::ReceiverRoots.extract(*_1) }
  Chain::SharedGems.report(runs, ARGV.each_slice(2).map(&:last))
end
