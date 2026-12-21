# frozen_string_literal: true

require "tmpdir"
require "fileutils"

parent = Class.new { def value = @base }
child = Class.new(parent) { def value = @override || super }
receiver = child.new
tags = {nil => ".nil_", false => ".false_", 0 => "(.other 0)", "" => "(.string 0)", "a" => "(.string 1)"}
values = tags.keys
observations = lambda do
  values.product(values).to_h do |override, base|
    receiver.instance_variable_set(:@override, override)
    receiver.instance_variable_set(:@base, base)
    hits = 0
    trace = TracePoint.new(:call) { |e| hits += 1 if e.defined_class == parent && e.method_id == :value }
    result = trace.enable { receiver.value }
    raise unless [0,1].include?(hits)
    [[override, base], [result, hits.zero? ? [0] : [0,1]]]
  end
end
before = observations.call
child.include(Module.new)
after = observations.call
lines = ["import FallbackDiff", "open Sigfactory.SuperResult Sigfactory.ControllerRenders",
         "def bodies : Nat → Body := fun i => if i == 0 then .fallback 0 else .terminal 1"]
[[before, "[.body 0,.body 1]"], [after, "[.body 0,.miss,.body 1]"]].each do |table, chain|
  table.each do |(a,b),(result,reads)|
    env = "(fun k => if k == 0 then #{tags.fetch(a)} else #{tags.fetch(b)})"
    lines << "#guard run bodies #{env} #{chain} == some (#{tags.fetch(result)},#{reads.inspect})"
  end
end
counts = Hash.new(0)
before.each do |old, (value, reads)|
  after.each do |fresh, (result, now)|
    args = (old + fresh).map { tags.fetch(_1) }.join(" ")
    lines << "#guard Sigfactory.FallbackDiff.same #{args} == #{value == result}"
    if reads.all? { old[_1] == fresh[_1] }
      raise unless value == result && reads == now
      counts[:covered] += 1
    else
      category = if value != result
        :different
      elsif now != reads
        :same_return_changed_path
      else
        :same_return_changed_read
      end
      counts[category] += 1
    end
  end
end

Dir.mktmpdir do |dir|
  %w[Lookup PartialLookup Super].each do |name|
    FileUtils.cp(File.join(__dir__, "../experiments/method_ast/#{name}.lean"), dir)
  end
  %w[PrefixInventory SuperInventory SuperResult FallbackDiff].each { FileUtils.cp(File.join(__dir__, "#{_1}.lean"), dir) }
  FileUtils.cp(File.expand_path("../contracts/gems/actionpack/controller_renders/ControllerRenders.lean", __dir__), dir)
  file = File.join(dir, "Replay.lean")
  File.write(file, lines.join("\n"))
  raise unless system({"SIGFACTORY_LEAN_CACHE" => dir}, File.expand_path("../../bin/lean-run", __dir__), "--check", file)
end
puts counts.inspect
