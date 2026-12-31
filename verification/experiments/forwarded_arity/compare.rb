# frozen_string_literal: true

require "open3"
require "prism"

model = File.read(File.join(__dir__, "Arity.lean")) + <<~LEAN
  open ForwardedArity
  #eval show IO Unit from do
    for r in [0:4] do
      for o in [0:3] do
        for rest in [false, true] do
          for f in [0:10] do
            for spread in [false, true] do
              IO.println (possible r o rest f spread)
LEAN
log, status = Open3.capture2e("lean", "--stdin", stdin_data: model, chdir: File.expand_path("../../lean", __dir__))
abort log unless status.success?
keys = (0..3).to_a.product((0..2).to_a, [false, true], (0..9).to_a, [false, true])
values = log.lines.map { |line| { "true" => true, "false" => false }.fetch(line.strip) }
abort log unless keys.size == values.size
table = keys.zip(values).to_h

class Router
  def direct(...)
    target(...)
  end

  def indirect(name, ...)
    send(name, ...)
  end
end

signatures = [
  "", "x", "x, y", "x, y = 0", "x = 0, y = 0, z", "x, y = 0, z",
  "*xs", "x, *xs, y", "x, y = 0, *xs, z", "x, y, z, *",
  "**kw", "x, **kw", "x, y = 0, **kw", "x, *xs, **kw",
  "...", "x, ...", "x, y, ...", "x, y = 0, ..."
]
calls = overlaps = 0
signatures.each do |signature|
  source = "def target(#{signature}) = :entered"
  parsed = Prism.parse(source)
  abort source unless parsed.success?
  params = parsed.value.statements.body.first.parameters
  required = Array(params&.requireds).size + Array(params&.posts).size
  optional = Array(params&.optionals).size
  rest = !!params&.rest || params&.keyword_rest.is_a?(Prism::ForwardingParameterNode)
  router = Class.new(Router) { class_eval(source) }.new
  [{}, { key: 1 }].each do |keywords|
    adjustment = keywords.empty? || params&.keyword_rest ? 0 : 1
    [[:direct], [:indirect, :target]].each do |route|
      results = (0..8).map do |n|
        calls += 1
        actual = begin
          router.public_send(*route, *Array.new(n, 1), **keywords) == :entered
        rescue ArgumentError => error
          raise unless error.message.start_with?("wrong number of arguments")
          false
        end
        key = [required, optional, rest, n + adjustment, false]
        abort [source, keywords, route, key, actual].inspect unless table.fetch(key) == actual
        actual
      end
      # All minima are at most three, so the shortest witness fits in this range.
      results.each_index do |fixed|
        key = [required, optional, rest, fixed + adjustment, true]
        abort [source, keywords, route, key].inspect unless table.fetch(key) == results.drop(fixed).any?
        overlaps += 1
      end
    end
  end
end
puts "#{signatures.size} signatures, #{calls} calls, #{overlaps} spread checks"
