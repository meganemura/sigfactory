# frozen_string_literal: true

require "tmpdir"
require "fileutils"

lines = ["import PublicForward", "open Sigfactory.PublicForward"]
visibilities = %i[public private protected]
layers = [:miss, *visibilities]
visibilities.product(layers, layers).each do |initial, middle, outer|
  base = Class.new do
    def probe = 7
    send(initial, :probe)
  end
  chain = [".body #{initial == :public} 7"]
  target = [middle, outer].reduce(base) do |parent, mode|
    chain.unshift(mode == :miss ? ".miss" : ".delegate #{mode == :public}")
    Class.new(parent) { send(mode, :probe) unless mode == :miss }
  end
  receiver = target.new
  raise unless receiver.__send__(:probe) == 7
  observed = begin
    "some #{receiver.public_send(:probe)}"
  rescue NoMethodError => e
    raise unless e.name == :probe && e.receiver.equal?(receiver)
    "none"
  end
  lines << "example : direct [#{chain.join(', ')}] = #{observed} := rfl"
end

Dir.mktmpdir do |dir|
  %w[Lookup PartialLookup].each do |name|
    FileUtils.cp(File.expand_path("../experiments/method_ast/#{name}.lean", __dir__), dir)
  end
  FileUtils.cp(File.join(__dir__, "PublicForward.lean"), dir)
  file = File.join(dir, "Replay.lean")
  File.write(file, lines.join("\n"))
  raise unless system({"SIGFACTORY_LEAN_CACHE" => dir}, File.expand_path("../../bin/lean-run", __dir__), "--check", file)
end
puts "#{lines.size - 2} public_send observations"
