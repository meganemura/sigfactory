# frozen_string_literal: true

require "tmpdir"
require "fileutils"
require_relative "../contracts/gems/activesupport/never_blank/never_blank"
require_relative "literal_visibility"

lines = ["import LiteralShape", "open Sigfactory.LiteralShape"]
programs = %i[miss public private].repeated_permutation(2).to_a
source = +""
programs.each_with_index do |pair, i|
  pair.each_with_index do |mode, j|
    method = mode == :miss ? "other" : "probe"
    modifier = mode == :private ? "private " : ""
    source << "module Layer#{i}X#{j}\n #{modifier}def #{method}: () -> true\nend\n"
  end
  source << "class Host#{i}\n prepend ::Layer#{i}X0\n prepend ::Layer#{i}X1\n def probe: () -> true\nend\n"
end

written = Contracts::Written.new(source)
Dir.mktmpdir do |dir|
  File.write(File.join(dir, "fixture.rbs"), source)
  loader = RBS::EnvironmentLoader.new
  loader.add(path: Pathname(dir))
  env = RBS::Environment.from_loader(loader).resolve_type_names
  builder = RBS::DefinitionBuilder.new(env: env)
  programs.each_with_index do |pair, i|
    host = Class.new { def probe = true }
    owners = {host => "::Host#{i}"}
    pair.each_with_index do |mode, j|
      layer = Module.new
      layer.define_method(mode == :miss ? :other : :probe) { true }
      layer.send(:private, :probe) if mode == :private
      host.prepend(layer)
      owners[layer] = "::Layer#{i}X#{j}"
    end
    actual = host.instance_method(:probe).owner
    method = builder.build_instance(RBS::TypeName.parse("::Host#{i}")).methods.fetch(:probe)
    raise pair.inspect unless owners.fetch(actual) == method.defined_in.to_s && host.public_method_defined?(:probe) == method.public?
    path = LiteralVisibility.path(source, written, "Host#{i}", "probe")
    raise pair.inspect unless path == pair.reverse.map { _1 == :miss ? ".miss" : ".hit" }
    lines << "#guard reachesLocal [#{path.join(', ')}] == #{actual == host}"
  end
  FileUtils.cp(File.join(__dir__, "../contracts/gems/activesupport/never_blank/NeverBlank.lean"), dir)
  FileUtils.cp(File.join(__dir__, "LiteralShape.lean"), dir)
  file = File.join(dir, "Replay.lean")
  File.write(file, lines.join("\n"))
  raise unless system({ "SIGFACTORY_LEAN_CACHE" => dir }, File.expand_path("../../bin/lean-run", __dir__), "--check", file)
end
puts "#{programs.size} Ruby, RBS and Lean comparisons passed"
