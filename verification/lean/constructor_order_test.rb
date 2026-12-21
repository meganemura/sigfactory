# frozen_string_literal: true

require "tmpdir"
require "fileutils"

class OrderParent
  attr_reader :field

  def initialize(events, published, log, write, leak, fail_at_end)
    events << @field if log
    @field = 2 if write
    published << self if leak
    raise ArgumentError if fail_at_end
    7
  end
end

class WriteFirst < OrderParent
  def initialize(value, *args)
    @field = value
    super(*args)
  end
end

class WriteLast < OrderParent
  def initialize(value, *args)
    super(*args)
    @field = value
  end
end

def observe(klass, value, flags)
  events = []
  published = []
  obj = klass.new(value, events, published, *flags)
  [true, events, !published.empty?, obj.field]
rescue ArgumentError
  raise unless flags.last
  [false, events, !published.empty?, published.first&.field]
end

lines = ["import ConstructorOrder", "open Sigfactory.ConstructorOrder"]
counts = Hash.new(0)
[nil, 1, 2].each do |value|
  [false,true].repeated_permutation(4) do |flags|
    log, write, leak, fail_at_end = flags
    old, fresh = [WriteFirst, WriteLast].map { observe(_1, value, flags) }
    counts[[fail_at_end, old == fresh]] += 1
    exit_value = fail_at_end ? "none" : "some 7"
    parent = "(fun #{write && !log ? "_f" : "f"} : Nat => (⟨#{exit_value},#{write ? 2 : 'f'},#{log ? '[f]' : '[]'},#{leak}⟩ : Result))"
    [old, fresh].each_with_index do |(ok,events,escaped,field), i|
      seen = ok || escaped ? "some #{field || 0}" : "none"
      expected = "(#{ok},#{events.map { _1 || 0 }.inspect},#{escaped},#{seen})"
      expr = i.zero? ? "#{parent} #{value || 0}" : "after #{value || 0} (#{parent} 0)"
      lines << "#guard observe (#{expr}) == #{expected}"
    end
  end
end
Dir.mktmpdir do |dir|
  FileUtils.cp(File.join(__dir__, "ConstructorOrder.lean"), dir)
  file = File.join(dir, "Replay.lean")
  File.write(file, lines.join("\n"))
  raise unless system({"SIGFACTORY_LEAN_CACHE" => dir}, File.expand_path("../../bin/lean-run", __dir__), "--check", file)
end
puts counts.inspect
