# frozen_string_literal: true

require "minitest/autorun"
require_relative "selection"

class ListDefinitionTest < Minitest::Test
  def test_chunk_boundaries_preserve_duplicates_and_order
    Dir.mktmpdir do |dir|
      file = File.join(dir, "Lists.lean")
      source = [0, 1, 256, 257, 512, 4001].map do |size|
        terms = Array.new(size) { |i| (i % 251).to_s }
        name = "terms#{size}"
        VerifiedGeneration.list_definition(name, "Nat", terms) +
          "#guard #{name} == (List.range #{size}).map (fun i => i % 251)\n"
      end.join
      File.write(file, source)
      log, status = Open3.capture2e("lean", file)
      assert status.success?, log
    end
  end
end
