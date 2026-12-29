# frozen_string_literal: true

require_relative "reach"

def writes(n, parent = nil, &emit)
  if n.is_a?(Prism::CallNode) && n.name == :[]= && n.receiver.is_a?(Prism::CallNode) &&
      n.receiver.name == :flash
    supported = n.attribute_write? && !n.safe_navigation? && !n.block && args(n).size == 2 &&
                args(n).none? { _1.is_a?(Prism::SplatNode) }
    literal = args(n).last.is_a?(Prism::StringNode) || args(n).last.is_a?(Prism::InterpolatedStringNode)
    discarded = parent.is_a?(Prism::StatementsNode) && parent.body.last != n
    emit.call([supported, literal, discarded])
  end
  n.compact_child_nodes.each { writes(_1, n, &emit) }
end

def audit(src)
  result = Prism.parse(src)
  raise unless result.success?
  found = []
  writes(result.value) { found << _1 }
  found
end
raise unless audit('flash[:tea] = "ok"; flash.[]=(:tea, "ok")') == [[true, true, true], [false, true, false]]
raise unless audit('flash[:tea] = msg') == [[true, false, false]]
counts = []
files(ARGV.fetch(0)) { |f, s| counts.concat(audit(s)) if f.start_with?("app/", "lib/") }
puts counts.tally.inspect
