# frozen_string_literal: true

require_relative "terminal_screen"
require_relative "../../../lib/sigfactory/ends/call_shapes"

class ShippedScreen < SlotRank
  def scan(src)
    @known ||= Set.new
    hits = Sigfactory::CallShapes.scan(src).map { |h| [h.line, h.call, h.name] }.to_set
    parsed = Prism.parse(src)
    raise unless parsed.success?
    visit(parsed.value)
    walk(parsed.value) do |fn|
      next unless fn.is_a?(Prism::DefNode)
      tail = Sigfactory::CallShapes.exit_of(fn)
      shape, = Sigfactory::CallShapes.before(tail)
      start = Sigfactory::CallShapes.shaped(shape)
      @known << tail if start && hits.include?([fn.location.start_line, start.location.start_line, start.name.to_s])
    end
  end

  def counts(pool = slots)
    pair = %i[params require]
    (edges[pair] & pool).filter_map do |id|
      next unless terminal_screen(self, id, pair) == [:permit]
      tail = single.fetch(id).first
      [@known.include?(tail), args(tail).any? { _1.is_a?(Prism::KeywordHashNode) }]
    end.tally
  end
end

if __FILE__ == $PROGRAM_NAME
  graphs = Hash.new { |h, app| h[app] = ShippedScreen.new }
  files(ARGV.fetch(0)) { |f, src, app| graphs[app].scan(src) if f.start_with?("app/", "lib/") }
  p graphs.values.map(&:counts).reduce({}) { |a, b| a.merge(b) { |_, x, y| x + y } }
end
