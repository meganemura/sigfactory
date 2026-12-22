# frozen_string_literal: true

require "tmpdir"
require "fileutils"

lines = ["import HookCaptures", "open Sigfactory.HookCaptures"]
%I[method_added singleton_method_added].each do |hook|
  [false, true].repeated_permutation(3) do |matches, initial, current|
    host = Class.new
    clock = Class.new
    clock.define_singleton_method(:at) { |i| Time.at(i) }
    kind = initial ? :benign : :active
    host.define_singleton_method(hook) do |name|
      if name == :extra && kind != :benign
        clock.define_singleton_method(:at) { |i| i.to_s }
      end
    end
    pinned = host.method(hook)
    old = clock.method(:at)
    kind = current ? :benign : :active
    table = hook == :method_added ? host : host.singleton_class
    table.define_method(matches ? :extra : :other) { nil }
    raise unless pinned == host.method(hook)
    preserved = old == clock.method(:at)
    raise unless preserved == clock.at(1).is_a?(Time)
    raise unless preserved == (!matches || current)
    lines << "#guard skip [⟨#{matches}, #{current}⟩] == #{preserved}"
  end
end

Dir.mktmpdir do |dir|
  FileUtils.cp(File.join(__dir__, "HookCaptures.lean"), dir)
  file = File.join(dir, "Replay.lean")
  File.write(file, lines.join("\n"))
  raise unless system({ "SIGFACTORY_LEAN_CACHE" => dir }, File.expand_path("../../bin/lean-run", __dir__), "--check", file)
end
puts "16 Ruby hook executions matched Lean"
