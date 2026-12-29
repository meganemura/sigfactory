# frozen_string_literal: true

require_relative "truth"

module Chain
  class Choice < Source
    # Bit zero selects the left for falsey inputs, bit one for truthy inputs.
    def self.discover(op, values)
      (0..3).select do |rule|
        values.all? do |left|
          right = Object.new
          called = false
          rhs = -> { called = true; right }
          result = op == :and ? (left && rhs.call) : (left || rhs.call)
          keep = rule[left ? 1 : 0] == 1
          result.equal?(keep ? left : right) && called != keep
        end
      end
    end

    def edge(target, kind, key, expr, requires = [])
      return super unless expr.is_a?(Prism::AndNode) || expr.is_a?(Prism::OrNode)

      input = Object.new
      edge(input, kind, key, expr.left)
      test = expr.is_a?(Prism::OrNode) ? :truthy : :falsey
      graph.add(target, kind, source: input, requires: requires + [test])
      edge(target, kind, key, expr.right, requires + [[input, test]])
    end

    def solve(puzzle, full)
      external = full ? (1 << puzzle.universe.size) - 1 : 0
      falsey = puzzle.mask("nil") | puzzle.mask("false")
      table = graph.rows.keys.to_h { [_1, external] }
      loop do
        after = graph.rows.transform_values do |edges|
          edges.reduce(0) do |sum, e|
            bits = e.stop ? external : (e.literal ? puzzle.mask(e.literal) : table.fetch(e.source))
            e.requires.each do |guard|
              case guard
              when :truthy then bits &= ~falsey
              when :falsey then bits &= falsey
              when Array
                id, test = guard
                bits = 0 if (table.fetch(id) & (test == :truthy ? falsey : ~falsey)).zero?
              end
            end
            sum | bits
          end
        end
        return table.select { |id, _| id.is_a?(String) } if after == table
        table = after
      end
    end

    def compare(tree)
      scan(tree)
      puzzle = Backbone.new(build)
      old = Truth.new.initialize_mode([:branch, :short_circuit])
      old.scan(tree)
      prior = Backbone.new(old.build)
      raise "Alphabet mismatch" unless puzzle.universe.sort_by(&:to_s) == prior.universe.sort_by(&:to_s)
      original = prior.witness(0)
      low, high = [false, true].map do |full|
        before = Truth.solve(prior, full: full, guarded: true)
        now = solve(puzzle, full)
        raise "Changed keys" unless before.keys.to_set == now.keys.to_set
        before.each_key.to_h do |id|
          a = prior.labels(before[id])
          b = puzzle.labels(now[id])
          raise "Expanded" unless (b - a).empty?
          [id, [a.size, b.size]]
        end
      end
      { original_losses: low.keys.count { original[_1].positive? && original[_1] != prior.upper[_1] && low[_1].last.zero? },
        lost: low.count { |_, (a, b)| a > b }, emptied: low.count { |_, (a, b)| a > 0 && b.zero? },
        narrowed: high.count { |_, (a, b)| a > b }, impossible: high.count { |_, (_, b)| b.zero? },
        fixed: low.keys.count { low[_1].last == high[_1].last && low[_1].last.positive? } }
    end
  end
end

if $PROGRAM_NAME == __FILE__
  p Chain::Choice.new.initialize_mode([:branch, :short_circuit]).compare(Prism.parse(Input.read(ARGV.first)).value)
end
