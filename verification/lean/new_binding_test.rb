# frozen_string_literal: true

require "tmpdir"
require "fileutils"
require_relative "../../lib/sigfactory/parameters"

# Use Ruby's own parameter reflection. Each tuple independently supplies
# leading, optional, rest and trailing counts for Positionals.Shape.
positions = {
  "" => [0, 0, false, 0], "a" => [1, 0, false, 0],
  "a, b" => [2, 0, false, 0], "a = 1" => [0, 1, false, 0],
  "a, b = 1, c" => [1, 1, false, 1], "*xs" => [0, 0, true, 0],
  "a, *xs, b" => [1, 0, true, 1]
}
keywords = {
  "" => ".hash", "**nil" => ".forbid",
  "x:" => '(.named ["x"] [] false)', "x: 1" => '(.named [] ["x"] false)',
  "x:, y: 1" => '(.named ["x"] ["y"] false)',
  "**kw" => "(.named [] [] true)", "x:, **kw" => '(.named ["x"] [] true)'
}
param = Data.define(:kind, :name)
signature = Data.define(:parameters)
call = Data.define(:arguments, :keywords, :spread)
checks = ["import NewBinding", "open Sigfactory.NewBinding"]
positions.each do |pos, shape|
  keywords.each do |kw, mode|
    args = [pos, kw].reject(&:empty?).join(", ")
    klass = Class.new
    klass.class_eval("def initialize(#{args}); @entered = true; end")
    method = signature.new(klass.instance_method(:initialize).parameters.map { |k, v| param.new(k.to_s, v) })
    (0..5).each do |n|
      [{}, { x: 1 }, { y: 1 }, { x: 1, y: 2 }].each do |keys|
        values = Array.new(n) { {} } # A braced hash stays positional.
        instance = klass.allocate
        begin
          instance.send(:initialize, *values, **keys)
        rescue ArgumentError
          # Entry, not normal return, is the observation.
        end
        entered = instance.instance_variable_defined?(:@entered)
        site = call.new(values, keys.transform_keys(&:to_s), nil)
        abort "Ruby mismatch #{args} #{n} #{keys}" unless Sigfactory::Parameters.takes?(method, site) == entered
        abort "spread rejected" unless Sigfactory::Parameters.takes?(method, site.with(spread: "*"))
        checks << "#guard takes ⟨#{shape.join(', ')}⟩ #{mode} #{n} #{site.keywords.keys.inspect} == #{entered}"
      end
    end
  end
end
Dir.mktmpdir do |dir|
  FileUtils.cp(%w[Positionals NewBinding].map { |name| File.join(__dir__, "#{name}.lean") }, dir)
  file = File.join(dir, "Compare.lean")
  File.write(file, checks.join("\n"))
  runner = File.expand_path("../../bin/lean-run", __dir__)
  abort "Lean mismatch" unless system({ "SIGFACTORY_LEAN_CACHE" => dir }, runner, "--check", file)
end
puts "#{checks.size - 2} Ruby entry observations agree with Parameters.takes? and Lean"
