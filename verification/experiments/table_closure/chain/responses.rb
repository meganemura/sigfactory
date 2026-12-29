# frozen_string_literal: true

require_relative "abrupt"

module Chain
  class Responses < Abrupt
    def model(expanded, reference, enabled = %i[head redirect_to])
      copy = Graph.new
      @seen = Hash.new { |h, k| h[k] = [] }
      expanded.rows.each do |id, edges|
        copy.rows[id] = edges.map do |edge|
          call = @calls[edge]
          next edge unless call && !call.receiver && %i[redirect_to head render].include?(call.name)
          @seen[id] << call.name
          next edge unless id.match?(/Controller#/) && reference.dig(id, 0) != :void
          next edge unless enabled.include?(call.name) && call.name != :render
          needs = [:controller_lookup, :wrapper_identity, :normal_response]
          needs << :integer_status if call.name == :redirect_to
          edge.with(stop: nil, literal: call.name == :head ? "true" : "::Integer",
                    requires: edge.requires | needs)
        end
      end
      Recursive.reduce(prune(copy))
    end

    def analyze(reference)
      expanded = exits
      before = Recursive.reduce(prune(expanded))
      after = model(expanded, reference)
      singles = %i[head redirect_to].to_h do |name|
        [name, model(expanded, reference, [name]).close.keys - before.close.keys]
      end
      selected = @seen.select { |id, _| %i[early rescue].include?(classification[id]) }
      direct = selected.keys.select { |id| after.rows[id] != before.rows[id] }
      table = after.close
      gained = table.except(*before.close.keys)
      checks = gained.map do |id, answer|
        status, type = reference[id]
        next status || :absent unless status == :typed && Graph.exact?(type)
        next :narrower if type == "bool" && answer.type == "true"
        answer.type == type ? :equal : :different
      end
      raise "Changed void" if gained.keys.any? { reference.dig(_1, 0) == :void }
      budget = Minimum.new(after).bounds.except(:decisions, :cycles)
      joint = gained.keys - singles.values.flatten
      counts = gained.keys.map { |id| id.split("#").first }.tally.values.tally
      raise "Unexpected standalone" unless (singles.values.flatten - gained.keys).empty?
      { singles: singles.transform_values(&:size), joint: joint.size, owners: counts, bounds: budget,
        selected: selected.size, changed: direct.size, gained: (direct & gained.keys).size,
        patterns: selected.keys.select { reference.dig(_1, 0) == :untyped }.map { selected[_1].uniq.sort }.tally,
        remaining: (direct - gained.keys).flat_map { |id| after.barriers(id, table) }.tally,
        panel: gained.size, checks: checks.tally, retained: Retain.new(graph, after, reference).measure }
    end
  end
end

if $PROGRAM_NAME == __FILE__
  scan = Chain::Responses.new.initialize_mode([:branch, :short_circuit] + Chain::Combination::RULES)
  scan.scan(Prism.parse(Input.read(ARGV.first)).value)
  scan.build
  p scan.analyze(inventory(ARGV.last))
end
