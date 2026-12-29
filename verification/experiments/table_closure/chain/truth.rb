# frozen_string_literal: true

require_relative "backbone"
require_relative "../transitions"

module Chain
  class Truth < Source
    def edge(target, kind, key, expr, requires = [])
      return super unless expr.is_a?(Prism::AndNode) || expr.is_a?(Prism::OrNode)

      guard = expr.is_a?(Prism::OrNode) ? :truthy : :falsey
      edge(target, kind, key, expr.left, requires + [guard])
      edge(target, kind, key, expr.right, requires)
    end

    def self.solve(puzzle, full:, guarded:)
      outside = full ? (1 << puzzle.universe.size) - 1 : 0
      falsey = puzzle.mask("nil") | puzzle.mask("false")
      table = puzzle.graph.rows.keys.to_h { [_1, outside] }
      loop do
        after = puzzle.graph.rows.transform_values do |edges|
          edges.reduce(0) do |sum, e|
            bits = if e.stop
                     outside
                   elsif e.literal
                     puzzle.mask(e.literal)
                   else
                     table.fetch(e.source)
                   end
            bits &= falsey if guarded && e.requires.include?(:falsey)
            bits &= ~falsey if guarded && e.requires.include?(:truthy)
            sum | bits
          end
        end
        return table if table == after
        table = after
      end
    end

    # Accept only flat unions, optionally wrapped once, with simple generic arguments.
    def self.parse(type)
      optional = type.end_with?("?")
      body = type.delete_suffix("?")
      body = body[1...-1] if body.start_with?("(") && body.end_with?(")")
      parts = body.split(" | ")
      return unless parts.all? { /\A(?:true|false|nil|bool|::\w+(?:::\w+)*(?:\[[\w:, ]+\])?)\z/.match?(_1) }

      parts.flat_map { _1 == "bool" ? %w[true false] : [_1] } + (optional ? ["nil"] : [])
    end

    def audit(ref)
      puzzle = Backbone.new(build)
      before, after = [false, true].map { Truth.solve(puzzle, full: false, guarded: _1) }
      top = Truth.solve(puzzle, full: true, guarded: true)
      raise "Wrong baseline" unless before == puzzle.witness(0)
      ids = before.keys.select { before[_1].positive? && before[_1] != puzzle.upper[_1] }
      ids.map do |id|
        status, type = ref[id]
        atoms = Truth.parse(type) if status == :typed
        state = if !atoms
                  status == :typed ? :unsupported : status
                elsif !(puzzle.labels(after[id]) - atoms).empty?
                  :review
                elsif !(puzzle.labels(before[id]) - atoms).empty?
                  :resolved
                else
                  :covered
                end
        [state, before[id] != after[id], after[id].zero?, top[id] == after[id]]
      end.tally
    end
  end
end

if $PROGRAM_NAME == __FILE__
  scan = Chain::Truth.new.initialize_mode([:branch, :short_circuit])
  scan.scan(Prism.parse(Input.read(ARGV.first)).value)
  p scan.audit(inventory(ARGV.last))
end
