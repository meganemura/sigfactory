# frozen_string_literal: true

require "minitest/autorun"
require_relative "callback_root"

class CallbackRootTest < Minitest::Test
  Probe = VerifiedChanges::CallbackRoot

  def test_reachable_paths
    assert_equal :unproven, Probe.verify_steps([])
    assert_equal :unreachable, Probe.verify_steps([:halt])
    assert_equal :initialized, Probe.verify_steps(%i[guarded keep])
    assert_equal :unproven, Probe.verify_steps([:optional])
    assert_equal :unproven, Probe.verify_steps(%i[set clear])
    assert_equal :unproven, Probe.verify_steps(%i[set uncertain])
    assert_equal :initialized, Probe.verify_steps(%i[optional set])
  end

  def test_unrelated_hook_is_not_proof
    trees = ["class A; before_action :load; end",
             "class B; def load; @record = value if ready; end; end"].map { Prism.parse(_1).value }
    assert_equal({ writes: 1, inside_if_or_unless: 1, hook_name_matches: 1 }, Probe.diagnose(trees, :@record))
  end
end
