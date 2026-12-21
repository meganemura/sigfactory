# frozen_string_literal: true

require "tmpdir"
require "fileutils"
require_relative "../../lib/sigfactory/parameters"

engine = Sigfactory::Parameters
param = Data.define(:kind, :name)
lines = ["import ParameterPositions", "open Sigfactory Sigfactory.ParameterPositions"]
accepted = rejected = 0
[0, 1, 2].repeated_permutation(3).each do |pre, opt, post|
  [false, true].each do |rest|
    next if post.positive? && opt.zero? && !rest
    slots = {pre: pre, opt: opt, post: post}.flat_map { |slot, n| n.times.map { [slot, _1] } }
    names = slots.map { |slot, i| "#{slot}#{i}" }
    args = names.map { _1.start_with?("opt") ? "#{_1}=nil" : _1 }
    args.insert(pre + opt, "*more") if rest
    # Only synthetic identifiers and bounded integer indices enter this fixture.
    klass = Class.new
    klass.class_eval("private; def probe(#{args.join(',')}); [#{names.join(',')}]; end")
    params = klass.instance_method(:probe).parameters.map { |kind, name| param.new(kind.to_s, name.to_s) }
    shape = "⟨#{pre}, #{opt}, #{rest}, #{post}⟩"
    (0..8).each do |n|
      given = Array.new(n) { _1.to_s }
      call = engine::Call.new("", 1, "probe", "", nil, nil, [], given.map { ["literal", _1] }, {}, nil)
      found = engine.match(params, call)
      begin
        actual = klass.new.send(:probe, *given)
      rescue ArgumentError
        raise if found
        rejected += 1
        lines << "#guard decide (#{n} < lower #{shape} ∨ (#{rest} = false ∧ upper #{shape} < #{n}))"
        next
      end
      raise args.inspect unless found && found.fetch_values(*names) == actual
      accepted += 1
      lines << "#guard decide (lower #{shape} ≤ #{n} ∧ (#{rest} = true ∨ #{n} ≤ upper #{shape}))"
      slots.zip(actual).each do |(slot, i), value|
        lines << "#guard atSlot #{shape} #{n} .#{slot} #{i} == #{value ? "some #{value}" : "none"}"
      end
    end
  end
end
Dir.mktmpdir do |dir|
  %w[Positionals ParameterPositions].each { FileUtils.cp(File.join(__dir__, "#{_1}.lean"), dir) }
  file = File.join(dir, "Replay.lean")
  File.write(file, lines.join("\n"))
  raise unless system({ "SIGFACTORY_LEAN_CACHE" => dir }, File.expand_path("../../bin/lean-run", __dir__), "--check", file)
end
puts "#{accepted} accepted, #{rejected} rejected"
