# frozen_string_literal: true

require_relative "recursive"

module Chain
  class Abrupt < Exits
    def initialize
      super
      @calls = {}.compare_by_identity
    end

    def edge(target, kind, key, expr, requires = [])
      first = graph.rows.fetch(target, []).size
      result = super
      if kind == :return && expr.is_a?(Prism::CallNode)
        graph.rows.fetch(target).drop(first).each do |e|
          @calls[e] ||= expr if e.stop == :external_call
        end
      end
      result
    end

    def category(call)
      return :unknown unless call
      if %i[raise fail].include?(call.name)
        return :exception if !call.receiver || call.receiver.slice == "::Kernel"
        return :qualified_exception
      end
      return :qualified if call.receiver
      return :predicate if call.name.to_s.end_with?("?")
      return :bare unless call.arguments
      :with_arguments
    end

    def prune(original)
      copy = Graph.new
      original.rows.each do |id, edges|
        skipped, kept = edges.partition { |e| category(@calls[e]) == :exception }
        copy.rows[id] = if skipped.empty? || kept.empty?
                          edges
                        else
                          needs = skipped.flat_map(&:requires) | [:kernel_lookup, :no_normal_return]
                          kept.map { |e| e.with(requires: e.requires | needs) }
                        end
      end
      copy
    end

    def inspect_exits(reference)
      expanded = exits
      selected = expanded.rows.select { |id, _| %i[early rescue].include?(classification[id]) }
      external = selected.transform_values { |es| es.select { _1.stop == :external_call } }.reject { |_, es| es.empty? }
      calls = external.values.flatten.map { @calls[_1] }
      touched = external.select { |_, es| es.any? { category(@calls[_1]) == :exception } }
      after = Recursive.reduce(prune(expanded))
      before = Recursive.reduce(expanded)
      changed = before.rows.keys.select { |id| before.rows[id] != after.rows[id] }
      table = after.close
      fresh = table.except(*before.close.keys)
      checks = fresh.map do |id, answer|
        status, type = reference[id]
        next status || :absent unless status == :typed && Graph.exact?(type)
        answer.type == type ? :equal : :different
      end
      origin_counts = changed.map { classification[_1] || :other }.tally
      impact = fresh.keys.map { classification[_1] || :other }.tally
      groups = calls.compact.reject { category(_1) == :exception }.group_by { _1.name }.values
      frequencies = groups.map(&:size).sort.reverse.take(5)
      responses = %i[redirect_to render head]
      kinds = calls.compact.select { |call| !call.receiver && responses.include?(call.name) }.map(&:name).tally
      related = external.keys.select do |id|
        external.fetch(id).any? { |e| @calls[e] && !@calls[e].receiver && responses.include?(@calls[e].name) }
      end
      controller = { occurrences: kinds, targets: related.size,
                     status: related.map { |id| reference.dig(id, 0) || :absent }.tally }
      bounds = Minimum.new(after).bounds.except(:cycles, :decisions)
      { responses: controller, bounds: bounds, checks: checks.tally, origins: origin_counts, gains: impact, top: frequencies, targets: external.size, categories: calls.map { category(_1) }.tally,
        exception_targets: touched.keys.map { classification[_1] }.tally,
        indexed_overrides: defs.keys.count { %w[raise fail].include?(_1.last) },
        changed: changed.size, gained: fresh.size,
        remaining: changed.reject { fresh.key?(_1) }.flat_map { |id| after.barriers(id, table) }.tally,
        retained: Retain.new(graph, after, reference).measure }
    end
  end
end

if $PROGRAM_NAME == __FILE__
  scan = Chain::Abrupt.new.initialize_mode([:branch, :short_circuit] + Chain::Combination::RULES)
  scan.scan(Prism.parse(Input.read(ARGV.first)).value)
  scan.build
  p scan.inspect_exits(inventory(ARGV.last))
end
