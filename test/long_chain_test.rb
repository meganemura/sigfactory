# frozen_string_literal: true

require "test_helper"
require "tmpdir"

class LongChainTest < Minitest::Test
  # Each round types one more method of a chain, so the number of rounds has
  # to follow the chain.
  def test_a_chain_longer_than_the_rounds_is_typed_to_its_end
    skip "scarp results unavailable" unless Sigfactory::ScarpProject.results_supported?

    length = Sigfactory::Workspace::ROUNDS + 6
    Dir.mktmpdir do |root|
      Probe.write(root, "chain.gemspec", 'Gem::Specification.new { |s| s.name = "chain" }')
      Probe.write(root, "lib/chain.rb", "class Chain\n  def step1 = 1\n#{(2..length).map { "  def step#{_1} = step#{_1 - 1}\n" }.join}end\n")
      status, _, err = Shop.sigfactory(root, "init")
      assert_equal 0, status, err
      File.write(File.join(root, "config/sigfactory.rb"), "Sigfactory.infer_types = true\n")
      status, out, err = Shop.sigfactory(root, "rbs")
      assert_equal 0, status, err
      refute_includes out, "still changed"
      assert_includes File.read(File.join(root, "sig/sigfactory/chain.rbs")), "def step#{length}: () ?{ (?) -> untyped } -> ::Integer\n"
    end
  end
end
