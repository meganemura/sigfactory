# frozen_string_literal: true

require "test_helper"
require "sigfactory/refusals/lent_nils"
require "sigfactory/scarp_project"

# The refusals of a nil in a test that a decided type leaves out.
class LentNilsTest < Minitest::Test
  Nils = Sigfactory::LentNils
  DECIDED = [["perform", "::User"], ["initialize", "::User | ::Order"], ["send_to", "::User | ::Order"], ["self.ship", "::Order"], ["pack", nil]].map do |method, type|
    Sigfactory::Parameters::Decision.new(owner: "::Digest", method:, parameter: "user", type:, reason: type ? nil : "why")
  end

  def lent?(method, given, asked, path: "test/jobs/digest_test.rb", text: "Digest.new.#{method}(@user)", reached: "::Digest##{method}", said: "Cannot pass a value of type `#{given}` as an argument of type `#{asked}`")
    row = Sigfactory::Diagnostic.new(path:, line: 1, column: text.index("@user"), severity: "error", id: "Ruby::ArgumentTypeMismatch", message: said, model: nil, kind: nil, name: nil, nil_read: nil, suggestion: nil)
    place = [1, 0, method]
    Nils.lent([row], Nils.types(DECIDED), -> { reached ? { place => Array(reached) } : {} }) { text } == [row]
  end

  def test_a_nil_that_the_decided_type_leaves_out
    assert lent?("perform", "(::User | nil)", "::User")
    assert lent?("perform_later", "(::User | nil)", "::User", reached: "::Digest.perform_later")
    assert lent?("perform", "(::User | nil)", "::User", text: "job.perform(1, user: @user)")
    assert lent?("send_to", "(nil | ::Order | ::User)", "(::User | ::Order)")
    assert lent?("send_to", "(::User | nil)", "(::User | ::Order)")
    assert lent?("ship", "(::Order | nil)", "::Order", path: "spec/ship_spec.rb", reached: "::Digest.ship")
  end

  # Another method of the name may take the same type and read the nil.
  def test_a_call_that_may_reach_another_method
    refute lent?("perform", "(::User | nil)", "::User", reached: "::Letter#perform")
    refute lent?("perform", "(::User | nil)", "::User", reached: ["::Digest#perform", "::Letter#perform"])
    refute lent?("perform", "(::User | nil)", "::User", reached: ["::Digest#perform", ""])
    refute lent?("perform", "(::User | nil)", "::User", reached: nil)
    refute lent?("ship", "(::Order | nil)", "::Order", reached: "::Digest#ship")
    refute lent?("new", "(::User | nil)", "(::User | ::Order)", reached: "::Digest.new")
  end

  def test_the_methods_that_a_scarp_document_names
    reached = lambda do |type, **more|
      entry = { "method_name" => "perform", "start" => { "line" => 1, "column" => 4 }, "receiver_type" => type, **more.transform_keys(&:to_s) }
      Sigfactory::ScarpProject.reached([entry])
    end
    assert_equal({ [1, 4, "perform"] => ["::Above#perform"] }, reached.call("::Digest", method_decls: ["::Above#perform"]))
    assert_equal({ [1, 4, "perform"] => ["::Digest#perform"] }, reached.call("::Digest"))
    assert_equal({ [1, 4, "perform"] => ["::Digest.perform"] }, reached.call("singleton(::Digest)", method_decls: []))
    ["(::Digest | nil)", "(::Digest | ::Letter)", "::Array[::Digest]", "untyped", "self", nil].each do |type|
      assert_equal({ [1, 4, "perform"] => [""] }, reached.call(type), type)
    end
  end

  def test_any_other_refusal
    refute lent?("perform", "(::User | nil)", "::User", path: "app/services/sender.rb")
    refute lent?("perform", "(::User | nil)", "::User", path: "test/mailers/previews/user_preview.rb")
    refute lent?("perform", "::Order", "::User")
    refute lent?("perform", "(::Order | nil)", "::User")
    refute lent?("perform", "(::Order | nil)", "::Order")
    refute lent?("pack", "(::User | nil)", "::User")
    refute lent?("other", "(::User | nil)", "::User")
    refute lent?("perform", "(::User | nil)", "::User", text: "other(@user) { perform }")
    refute lent?("perform", "", "", said: "Type `(::User | nil)` does not have method `perform`")
  end
end
