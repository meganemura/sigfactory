# frozen_string_literal: true

require "tmpdir"
require "fileutils"

class EffectParent
  def initialize(value, base, initial, mode)
    @override, @base, @state, @mode = value, base, initial, mode
    @events = []
  end

  def value
    @state += 1 if @mode == :increment
    @state = 0 if @mode == :clear
    @events << 1 if @mode == :log
    raise ArgumentError if @base == :raises
    @base
  end

  def observe
    [value, @state, @events]
  rescue ArgumentError
    [:raises, @state, @events]
  end
end

class TruthFallback < EffectParent
  def value = @override || super
end

class NilFallback < EffectParent
  def value = @override.nil? ? super : @override
end

tags = {false => ".false_", nil => ".nil_", 0 => "(.other 0)", "" => "(.string 0)", true => "(.other 1)"}
encode = lambda do |(exit, state, events)|
  outcome = exit == :raises ? ".raises" : ".returns #{tags.fetch(exit)}"
  "⟨#{outcome},#{state},#{events.inspect}⟩"
end
lines = ["import FallbackEffects", "open Sigfactory.FallbackEffects"]
counts = Hash.new(0)
tags.keys.product([false, nil, 0, :raises], [0, 2], %i[pure increment clear log]).each do |args|
  v, _, s, = args
  parent, old, fresh = [EffectParent, TruthFallback, NilFallback].map { _1.new(*args).observe }
  expr = "#{tags.fetch(v)} #{s} #{encode.call(parent)}"
  lines << "#guard original #{expr} == #{encode.call(old)}"
  lines << "#guard edited #{expr} == #{encode.call(fresh)}"
  counts[if old == fresh
    :same
  elsif old.first == fresh.first
    :effect_only
  elsif old.first == :raises
    :exception
  else
    :return
  end] += 1
end
# The predicate assumption is necessary.
custom = Object.new
def custom.nil? = true
raise unless TruthFallback.new(custom, 0, 0, :pure).value.equal?(custom)
raise unless NilFallback.new(custom, 0, 0, :pure).value == 0

Dir.mktmpdir do |dir|
  %w[Lookup PartialLookup Super].each do |name|
    FileUtils.cp(File.join(__dir__, "../experiments/method_ast/#{name}.lean"), dir)
  end
  %w[PrefixInventory SuperInventory SuperResult FallbackDiff FallbackEffects].each do |name|
    FileUtils.cp(File.join(__dir__, "#{name}.lean"), dir)
  end
  FileUtils.cp(File.expand_path("../contracts/gems/actionpack/controller_renders/ControllerRenders.lean", __dir__), dir)
  file = File.join(dir, "Replay.lean")
  File.write(file, lines.join("\n"))
  raise unless system({"SIGFACTORY_LEAN_CACHE" => dir}, File.expand_path("../../bin/lean-run", __dir__), "--check", file)
end
puts counts.inspect
