# frozen_string_literal: true

require "tmpdir"
require "fileutils"
require "json"

# Synthetic scale control. Keep the expected states independent of row decoding.
keys = Array.new(4001) { |i| "k#{i}" }
rows = keys.map { |k| "(#{k.to_json},#{k == keys.first ? [keys.last].to_json : '[]'},[],\"s\")" }
rows[-1] = "(\"k4000\",[],[.other],\"s\")"
Dir.mktmpdir do |dir|
  %w[Withdrawal ChunkPreservation].each do |name|
    FileUtils.cp(File.expand_path("../lean/#{name}.lean", __dir__), dir)
  end
  file = File.join(dir, "Scale.lean")
  File.open(file, "w") do |io|
    io.puts "import ChunkPreservation", "open Withdrawal Withdrawal.ChunkPreservation"
    names = rows.each_slice(256).with_index.map do |slice, i|
      io.puts "def part#{i} : List Row := [#{slice.join(',')}]"
      "part#{i}"
    end
    {initial: keys, finalKeys: keys[1...-1]}.each do |name, state|
      parts = state.each_slice(256).with_index.map do |slice, i|
        io.puts "def #{name}#{i} : Keys := #{slice.to_json}"
        "#{name}#{i}"
      end
      io.puts "def #{name} : Keys := [#{parts.join(',')}].flatten"
    end
    io.puts <<~LEAN
      def rows : List Row := [#{names.join(',')}].flatten
      #guard rows.map Prod.fst == initial
      #guard Withdrawal.round (graph rows) initial == initial.dropLast
      #guard accepts (graph rows) initial finalKeys
      #guard !accepts (graph rows) initial initial.dropLast
    LEAN
  end
  abort "scale replay failed" unless system({"SIGFACTORY_LEAN_CACHE" => dir},
    File.expand_path("../../bin/lean-run", __dir__), "--check", file)
end
puts "4001 rows, 16 blocks, two removals across a block boundary"
