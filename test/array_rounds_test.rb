# frozen_string_literal: true

require "test_helper"

# A budget extension asks the checker again. It must never turn a
# withdrawal, a changed concrete element or a cycle into unbounded growth.
class ArrayRoundsTest < Minitest::Test
  R = Sigfactory::Results

  def round(*types)
    methods = types.each_with_index.map do |type, index|
      R::Decision.new(owner: "::Sample", name: "item#{index}", singleton: false, type: type, reason: nil, pure: false)
    end
    R::Decisions.new(methods: methods, variables: [], parameters: [])
  end

  def test_only_new_links_allow_a_bounded_array_refinement
    old = round("::Array[untyped]", nil)
    now = round("::Array[::String]", "::Integer")
    assert R.grown?(old, now)
    refute R.grew?(old, now)
    refute R.grown?(old, round("::Array[::String]", nil))
    refute R.grown?(old, round("::Array[::String] | nil", "::Integer"))
    refute R.grown?(old, round("::Array[::Array[untyped]]", "::Integer"))
    refute R.grown?(old, round(nil, "::Integer"))
    refute R.grown?(round("::Array[::Integer]", nil), now)
    refute R.grown?(round("::Array[untyped]", nil, "::String"), round("::Array[::String]", "::Integer", nil))
  end

  def test_a_check_in_another_class_preserves_the_chain
    skip "scarp results unavailable" unless Sigfactory::ScarpProject.results_supported?

    cases = Module.new
    cases.module_eval(File.read(File.join(__dir__, "probes/array-rounds/cases.rb")))
    switches = %w[SIGFACTORY_BOT_RESULTS SIGFACTORY_TUPLE_RESULTS SIGFACTORY_LITERAL_RESULTS SIGFACTORY_CHECKER]
    saved = switches.to_h { [_1, ENV[_1]] }
    begin
      switches.each { ENV[_1] = "1" }
      ENV["SIGFACTORY_CHECKER"] = "scarp"
      [cases::CASES.last, cases::CASES.first].each do |_, source, *|
        Dir.mktmpdir do |root|
          Probe.write(root, "sample.gemspec", 'Gem::Specification.new { |s| s.name = "sample" }')
          Probe.write(root, "lib/probe.rb", source)
          Probe.write(root, "config/sigfactory.rb", "Sigfactory.infer_types = true\n")
          status, out, err = Shop.sigfactory(root, "init")
          assert_equal 0, status, err
          refute_match(/still changed/, out + err)
          assert_match(/def step18: .* -> ::Integer$/, File.read(File.join(root, "sig/sigfactory/chain.rbs")))
        end
      end
    ensure
      saved.each { |name, value| ENV[name] = value }
    end
  end
end
