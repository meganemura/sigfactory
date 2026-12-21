# frozen_string_literal: true

require_relative "../lean/selector_replay"
require "prism"

histogram = Hash.new(0)
ARGV.each do |root|
  files = Dir[File.join(root, "{app,lib,config/initializers}/**/*.rb")]
  abort "missing target" if files.empty?
  files.each do |file|
    tree = Prism.parse_file(file)
    abort "parse failed" unless tree.success?
    tree.value.breadth_first_search do |node|
      if node.is_a?(Prism::BeginNode) && node.rescue_clause
        clause = node.rescue_clause
        n = 0
        while clause
          n += 1
          clause = clause.subsequent
        end
        histogram[n] += 1
      end
      false
    end
  end
end
p histogram

def choose(error, pre, a, b, left, right)
  raise error
rescue pre
  0
rescue a
  left
rescue b
  right
rescue RuntimeError
  3
end

lines = ["import RescueOrder", "open Sigfactory.RescueOrder"]
count = changed = 0
[ArgumentError, IOError, RuntimeError, StandardError, EOFError].product(
  [ArgumentError, StandardError], [IOError, StandardError, ArgumentError],
  [IOError, StandardError, ArgumentError], [1, 2]
).each do |kind, pre, a, b, output|
  results = [[a, b, 1, output], [b, a, output, 1]].map do |x, y, left, right|
    err = kind.new
    expected = begin
      "some #{choose(err, pre, x, y, left, right)}"
    rescue StandardError => e
      raise unless e.equal?(err)
      "none"
    end
    clauses = [[pre, 0], [x, left], [y, right], [RuntimeError, 3]].map do |klass, id|
      "⟨fun _ => #{err.is_a?(klass)}, #{id}⟩"
    end
    lines << "#guard first 0 [#{clauses.join(', ')}] == #{expected}"
    expected
  end
  count += 1
  changed += 1 if results.uniq.size == 2
end
SelectorReplay.verify(lines)
puts "#{changed}/#{count} pairs changed"

# Outside the theorem: matching itself leaves an observable trace.
log = []
miss = Module.new
hit = Module.new
miss.define_singleton_method(:===) { |_| log << :miss; false }
hit.define_singleton_method(:===) { |_| log << :hit; true }
raise unless choose(IOError.new, ArgumentError, miss, hit, 1, 2) == 2
raise unless log == [:miss, :hit]
log.clear
raise unless choose(IOError.new, ArgumentError, hit, miss, 2, 1) == 2
raise unless log == [:hit]
