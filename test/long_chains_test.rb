# frozen_string_literal: true

require "test_helper"
require "tmpdir"

# The rounds go on past their limit while each only adds types (Results.grew?).
class LongChainsTest < Minitest::Test
  LINKS = Sigfactory::Workspace::ROUNDS + 4

  def test_the_end_of_a_long_chain_of_calls_gets_its_type
    skip "scarp results unavailable" unless Sigfactory::ScarpProject.results_supported?

    chain = (1...LINKS).map { "  def link#{_1} = link#{_1 + 1}\n" }.join
    err, rbs = written("class Chain\n#{chain}  def link#{LINKS} = \"end\"\nend\n")
    refute_match(/still changed/, err)
    (1..LINKS).each { assert_match(/def link#{_1}: .* -> ::String$/, rbs) }
  end

  # Where the last type comes in the round that ends the count, the next one
  # only changes why a reader of it has none, and all rounds then agree.
  def test_a_round_that_changes_only_a_reason_ends_nothing
    skip "scarp results unavailable" unless Sigfactory::ScarpProject.results_supported?

    [0, 1, 2].each do |more|
      links = Sigfactory::Workspace::ROUNDS - 2 + more
      chain = (1...links).map { "  def link#{_1} = link#{_1 + 1}\n" }.join
      _, _, untyped = written("class Chain\n#{chain}  def link#{links} = \"end\"\n\n  def past = link1.unknown_to_all\nend\n")
      assert_includes untyped, "the result of `unknown_to_all` on line"
    end
  end

  def test_what_counts_as_growing
    none = decisions(a: nil, b: nil)
    one = decisions(a: "::String", b: nil)
    assert Sigfactory::Results.grew?(none, one)
    refute Sigfactory::Results.grew?(one, one)
    refute Sigfactory::Results.grew?(one, none)
    assert Sigfactory::Results.same_types?(one, decisions(a: "::String", b: nil, c: nil))
    refute Sigfactory::Results.same_types?(none, one)
    refute Sigfactory::Results.same_types?(one, decisions(a: "::Integer", b: nil))
    # Rows with no type that come and go are no growth.
    refute Sigfactory::Results.grew?(none, decisions(c: nil))
    refute Sigfactory::Results.grew?(one, decisions(a: "::Integer", b: "::String"))
  end

  private

  def decisions(types)
    rows = types.map { |name, type| Sigfactory::Results::Variable.new(owner: "::Chain", name: "@#{name}", type:, reason: nil) }
    Sigfactory::Results::Decisions.new(methods: [], variables: rows, parameters: [], interfaces: [], blocks: [], answers: [])
  end

  def written(source)
    Dir.mktmpdir do |root|
      Probe.write(root, "chain.gemspec", 'Gem::Specification.new { |s| s.name = "chain" }')
      Probe.write(root, "lib/chain.rb", source)
      status, _, err = Shop.sigfactory(root, "init")
      assert_equal 0, status, err
      File.write(File.join(root, "config/sigfactory.rb"), "Sigfactory.infer_types = true\n")
      status, _, err = Shop.sigfactory(root, "rbs")
      assert_equal 0, status, err
      reasons = JSON.parse(File.read(File.join(root, ".sigfactory/results.json")))["methods"].filter_map { _1["reason"] }
      [err, Dir[File.join(root, "sig/sigfactory/*.rbs")].map { File.read(_1) }.join, reasons.join("\n")]
    end
  end
end
