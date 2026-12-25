# frozen_string_literal: true

require "test_helper"
require "sigfactory/refusals/lent_nils"

# The refusals of a nil in a test that a decided type leaves out.
class LentNilsTest < Minitest::Test
  Nils = Sigfactory::LentNils
  DECIDED = [["perform", "::User"], ["initialize", "::User | ::Order"], ["self.ship", "::Order"], ["pack", nil]].map do |method, type|
    Sigfactory::Parameters::Decision.new(owner: "::Digest", method:, parameter: "user", type:, reason: type ? nil : "why")
  end

  def lent?(method, given, asked, path: "test/jobs/digest_test.rb", text: "Digest.new.#{method}(@user)", said: "Cannot pass a value of type `#{given}` as an argument of type `#{asked}`")
    row = Sigfactory::Diagnostic.new(path:, line: 1, column: text.index("@user"), severity: "error", id: "Ruby::ArgumentTypeMismatch", message: said, model: nil, kind: nil, name: nil, nil_read: nil, suggestion: nil)
    Nils.lent([row], Nils.types(DECIDED)) { text } == [row]
  end

  def test_a_nil_that_the_decided_type_leaves_out
    assert lent?("perform", "(::User | nil)", "::User")
    assert lent?("perform_later", "(::User | nil)", "::User")
    assert lent?("new", "(nil | ::Order | ::User)", "(::User | ::Order)")
    assert lent?("new", "(::User | nil)", "(::User | ::Order)")
    assert lent?("perform", "(::User | nil)", "::User", text: "job.perform(1, user: @user)")
    assert lent?("ship", "(::Order | nil)", "::Order", path: "spec/ship_spec.rb")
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
