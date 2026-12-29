# frozen_string_literal: true

require_relative "reads"

module Chain
  class Pass < Reads
    def build
      @passed = {}
      super
    end

    def edge(target, kind, key, expr, requires = [])
      result = super
      if [:pass, :new].include?(kind) && expr.is_a?(Prism::CallNode) &&
         operation(expr) == :index && plain?(expr.receiver, :params)
        @passed[expr.location.start_offset] = [target, graph.rows.fetch(target).last]
      end
      result
    end

    def impact(tree, modules)
      stats = inventory(tree, modules)
      raise "Eligibility mismatch" unless stats[:arguments].fetch(:positional, 0) == @eligible.size
      selected = @passed.slice(*@eligible.to_a)
      targets = selected.values.map(&:first).uniq
      replacements = selected.values.to_h { |_, edge| [edge.object_id, true] }
      # A symbolic root replaces just the argument edge. All competing
      # inputs and stopped equations are retained.
      alternative = Graph.new
      root = "shared-input"
      alternative.add(root, :input, stop: :external)
      graph.rows.each do |target, edges|
        edges.each do |edge|
          if replacements.key?(edge.object_id)
            alternative.add(target, edge.kind, source: root, requires: edge.requires + [:input_bound])
          else
            alternative.add(target, edge.kind, **edge.to_h.except(:kind, :target))
          end
        end
      end
      before = Minimum.new(alternative).close([])
      after = Minimum.new(alternative).close([root])
      delta = (after - before - [root]).to_a
      missing = targets - delta
      reasons = missing.flat_map do |target|
        alternative.rows.fetch(target).filter_map do |edge|
          edge.stop || (:unresolved if edge.source && !after.include?(edge.source))
        end
      end
      { eligible: @eligible.size, linked: selected.size, destinations: targets.size,
        reached: (targets & delta).size, following: (delta - targets).map { _1[0] }.tally,
        blocked: missing.size, reasons: reasons.tally }
    end
  end
end

if $PROGRAM_NAME == __FILE__
  root, project = ARGV
  tree = Prism.parse(Input.read(root)).value
  scan = Chain::Pass.new(:origin).initialize_mode([:branch, :short_circuit])
  scan.scan(tree)
  scan.build
  modules = JSON.parse(File.read(File.join(project, ".sigfactory/cache/lookup-5.json"))).fetch("modules")
  p scan.impact(tree, modules)
end
