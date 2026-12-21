# frozen_string_literal: true

require "tmpdir"
require "fileutils"

lines = ["import DefinitionEffects", "open Sigfactory.DefinitionEffects"]
[false, true].repeated_permutation(3) do |same_owner, same_name, hook|
  target = Class.new { def a = :old }
  host = same_owner ? target : Class.new
  name = same_name ? :a : :b
  mixin = Module.new
  mixin.define_method(name) { :new }
  if hook
    mixin.define_singleton_method(:prepended) do |_|
      target.define_method(:a) { :changed }
    end
  end
  host.prepend(mixin)
  preserved = target.new.a == :old
  effect = %Q(⟨some ["#{same_owner ? 'X' : 'Y'}"],some ["#{name}"]⟩)
  lines << %Q(#guard accept [#{effect}] ["X"] "a" [⟨"callback",#{hook},[]⟩] ["callback"] == #{preserved})
end

Dir.mktmpdir do |dir|
  %w[DefinitionEffects MixinFootprint DispatchEffects SelectorBound SendLookup PrimitiveSend NewBinding Positionals].each do |name|
    FileUtils.cp(File.join(__dir__, "#{name}.lean"), dir)
  end
  %w[Lookup PartialLookup].each do |name|
    FileUtils.cp(File.join(__dir__, "../experiments/method_ast/#{name}.lean"), dir)
  end
  file = File.join(dir, "Replay.lean")
  File.write(file, lines.join("\n"))
  raise unless system({"SIGFACTORY_LEAN_CACHE" => dir}, File.expand_path("../../bin/lean-run", __dir__), "--check", file)
end
puts "Eight direct and indirect effect fixtures checked"
