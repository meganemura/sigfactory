# frozen_string_literal: true

require "minitest/autorun"
require_relative "components"

class ComponentsTest < Minitest::Test
  def test_three_slots
    keys = %w[x y z]
    types = %w[::String ::Integer]
    choices = [nil, *keys, *types, :join]
    choices.repeated_permutation(3) do |rows|
      graph = Chain::Graph.new
      keys.zip(rows).each do |id, row|
        case row
        when nil then graph.add(id, :return, stop: :unknown)
        when :join
          graph.add(id, :return, source: "x")
          graph.add(id, :return, literal: types.first)
        when *keys then graph.add(id, :return, source: row)
        else graph.add(id, :return, literal: row)
        end
      end
      known = Components.implication(graph)
      answers = Components.classify(graph)
      # Restrict enumeration to the queried connected component.
      keys.each do |key|
        scope = [key]
        loop do
          before = scope.size
          graph.rows.each do |id, edges|
            group = [id, *edges.filter_map(&:source)]
            scope |= group if scope.intersect?(group)
          end
          break if before == scope.size
        end
        values = types.repeated_permutation(scope.size).filter_map do |tuple|
          model = scope.zip(tuple).to_h
          model[key] if scope.all? do |id|
            graph.rows[id].all? { |e| e.stop || model[id] == (e.literal || model[e.source]) }
          end
        end.uniq
        expected = case values.size
                   when 0 then [:conflict]
                   when 1 then [known.key?(key) ? :forward : :extra, values.first]
                   else [:alternative]
                   end
        assert_equal expected, answers[key]
      end
    end
  end
end
