# frozen_string_literal: true

require "tmpdir"
require "fileutils"

class FreezingParent
  attr_reader :field

  def initialize(events, published, log, write, leak, freeze_now, fail_at_end)
    events << @field if log
    @field = 2 if write
    published << self if leak
    freeze if freeze_now
    raise ArgumentError if fail_at_end
    7
  end
end

class EarlyWrite < FreezingParent
  def initialize(value, *args)
    @field = value
    super(*args)
  end
end

class LateWrite < FreezingParent
  def initialize(value, *args)
    super(*args)
    @field = value
  end
end

def observation(klass, value, flags)
  events = []
  published = []
  begin
    object = klass.new(value, events, published, *flags)
    exit_kind = :success
  rescue ArgumentError
    raise unless flags.last
    exit_kind = :parentError
    object = published.first
  rescue FrozenError => error
    exit_kind = :frozenError
    object = error.receiver
    raise unless object.instance_of?(klass) && object.frozen?
  end
  visible = object ? "some (#{object.field || 0},#{object.frozen?})" : "none"
  "⟨.#{exit_kind},#{events.map { _1 || 0 }.inspect},#{!published.empty?},#{visible}⟩"
end

lines = ["import ConstructorFreeze", "open Sigfactory.ConstructorFreeze"]
counts = Hash.new(0)
[nil,1,2].each do |value|
  [false,true].repeated_permutation(5) do |flags|
    log, write, leak, freeze_now, fail_at_end = flags
    prior, fresh = [EarlyWrite,LateWrite].map { observation(_1, value, flags) }
    exit_value = fail_at_end ? "none" : "some 7"
    parent = lambda do |field|
      "⟨⟨#{exit_value},#{write ? 2 : field},#{log ? [field] : []},#{leak}⟩,#{freeze_now}⟩"
    end
    lines << "#guard view #{parent.call(value || 0)} == #{prior}"
    lines << "#guard delayed #{value || 0} #{parent.call(0)} == #{fresh}"
    counts[fresh.include?(".frozenError") ? :frozen_error : prior == fresh ? :equal : :other_change] += 1
  end
end
Dir.mktmpdir do |dir|
  %w[ConstructorOrder ConstructorFreeze].each { FileUtils.cp(File.join(__dir__, "#{_1}.lean"), dir) }
  file = File.join(dir, "Replay.lean")
  File.write(file, lines.join("\n"))
  raise unless system({"SIGFACTORY_LEAN_CACHE" => dir}, File.expand_path("../../bin/lean-run", __dir__), "--check", file)
end
puts counts.inspect
