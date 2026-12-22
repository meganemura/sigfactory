# frozen_string_literal: true

require "tmpdir"
require "fileutils"

lines = ["import RangeEffects", "open Sigfactory.DefinitionEffects"]
[false, true].repeated_permutation(3) do |same_owner, same_name, hook|
  target = Class.new
  target.define_singleton_method(:at) { |i| Time.at(i) }
  host = same_owner ? target : Class.new
  name = same_name ? :at : :other
  if hook
    host.define_singleton_method(:singleton_method_added) do |added|
      next if added == :singleton_method_added || @busy

      @busy = true
      target.define_singleton_method(:at) { |i| i.to_s }
    end
  end
  before = target.method(:at)
  host.define_singleton_method(name) { |i| i.to_s }
  preserved = target.method(:at) == before
  raise unless preserved == (target.at(1).is_a?(Time))
  owner = same_owner ? "target" : "other"
  effect = %Q(⟨some ["#{owner}"],some ["#{name}"]⟩)
  lines << %Q(#guard accept [#{effect}] ["target"] "at" [⟨"added",#{hook},[]⟩] ["added"] == #{preserved})
end
lines << '#guard !accept [⟨some ["target"], none⟩] ["target"] "at" [] []'
lines << '#guard !accept [⟨some ["other"], none⟩] ["target"] "at" [] ["added"]'
lines << '#guard accept [⟨some ["other"], none⟩] ["target"] "at" [] []'
Dir.mktmpdir do |dir|
  %w[RangeEffects RangeLookup RangeOverloads MapResults DefinitionEffects MixinFootprint DispatchEffects SelectorBound SendLookup PrimitiveSend NewBinding Positionals].each do |name|
    FileUtils.cp(File.join(__dir__, "#{name}.lean"), dir)
  end
  %w[Lookup PartialLookup].each do |name|
    FileUtils.cp(File.join(__dir__, "../experiments/method_ast/#{name}.lean"), dir)
  end
  file = File.join(dir, "Replay.lean")
  File.write(file, lines.join("\n"))
  raise unless system({"SIGFACTORY_LEAN_CACHE" => dir}, File.expand_path("../../bin/lean-run", __dir__), "--check", file)
end
puts "Eight singleton mutations and three unknown-effect checks passed"
