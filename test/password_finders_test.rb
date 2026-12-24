# frozen_string_literal: true

require "test_helper"
require "tmpdir"
require "sigfactory/contracts"
require "sigfactory/workspace"

# The types of the finders that has_secure_password gives a model. The small
# texts are read as Workspace reads an app's, and the signatures are written
# from the shop's facts, as if its customers had a password.
class PasswordFindersTest < Minitest::Test
  C = Sigfactory::Contracts
  # A relation runs them while the contract on what a relation hands on stands.
  SHIPPED = C.shipped.select { _1.name.start_with?("activerecord/password_finders", "activerecord/relation_class_methods") }
  EXPANSIONS = { "password_models" => [{ "model" => "Customer" }], "password_tokens" => [{ "attribute" => "password", "model" => "Customer" }] }.freeze
  NONE = { "password_models" => [], "password_tokens" => [] }.freeze
  TOKEN = "find_by_password_reset_token"

  F = Sigfactory::Facts
  MAKER = "ActiveModel::SecurePassword::ClassMethods#has_secure_password@0"
  # What Reflect says of the two finders of a model with a password.
  FOUND = [["authenticate_by", "activerecord", "lib/active_record/secure_password.rb", "def", nil, "attributes"],
           [TOKEN, "activemodel", "lib/active_model/secure_password.rb", "generated", MAKER, "token"]].map do |name, gem, path, defined_as, defined_by, parameter|
    F::TypedMethod.new(owner: "Customer::<<self", name:, state: "defined", gem:, path:, defined_as:, defined_by:, reads: nil, ahead: [], parameters: [F::Parameter.new(kind: "req", name: parameter)])
  end

  # The methods that their bodies call on self, with nothing in front.
  CALLED = SHIPPED.flat_map { |contract| contract.typed.flat_map(&:calls).map { |call| [call, contract.premises.find { _1.key == "#{call}@0" }] } }.uniq.map do |call, body|
    F::TypedMethod.new(owner: call.split("#").first, name: call.split("#").last, state: "defined", gem: body.gem, path: body.path, defined_as: "def", defined_by: nil, reads: nil, ahead: [], parameters: nil)
  end

  def facts(expansions = EXPANSIONS)
    return Shop.facts.with(expansions: Shop.facts.expansions.merge(expansions)) if expansions == NONE

    made = F::Method.new(name: TOKEN, singleton: true, visibility: "public", attribute_writer: false, parameters: FOUND.last.parameters)
    models = Shop.facts.models.map { _1.name == "Customer" ? _1.with(generated_methods: _1.generated_methods + [made]) : _1 }
    Shop.facts.with(expansions: Shop.facts.expansions.merge(expansions), models:, typed_methods: Shop.facts.typed_methods + FOUND + CALLED)
  end

  def places(text)
    Dir.mktmpdir do |root|
      FileUtils.mkdir_p(File.join(root, "app/models"))
      File.write(File.join(root, "app/models/late.rb"), text)
      Sigfactory::Workspace.new(root, contracts: SHIPPED).send(:written_variables, ["app/models/late.rb"], facts)
    end
  end

  def customer(expansions = EXPANSIONS) = Sigfactory::Signatures.of(facts(expansions), Shop.declarations, Shop.outlines, SHIPPED).find { |path, _| path == "customer.rbs" }.last

  def test_the_finders_give_the_model_or_nil
    assert_match(/def self\.authenticate_by: .* -> ::Customer\?$/, customer)
    assert_match(/def self\.#{TOKEN}: .* -> ::Customer\?$/, customer)
  end

  def test_a_relation_runs_the_models_finders
    assert_equal 3, customer.scan(/%a\{forwards_to: ::Customer\.authenticate_by\} def authenticate_by: .* -> ::Customer\?$/).size
  end

  # A record is no relation of its model.
  def test_a_record_answers_neither
    record = customer[/^class ::Customer < .*?^end\n/m]
    refute_match(/def (?:authenticate_by|#{TOKEN}):/, record)
    refute_match(/ def (?:authenticate_by|#{TOKEN}):/, customer[/^interface ::Customer::_Unsaved.*?^end\n/m])
  end

  def test_a_model_with_no_password_has_neither
    refute_match(/authenticate_by|reset_token/, customer(NONE))
  end

  def test_what_takes_the_types_away
    keys = C.expand(SHIPPED, EXPANSIONS).flat_map(&:typed).map(&:method_name)
    lost = ["def Customer.authenticate_by(*) = 7\ndef Customer.#{TOKEN}(*) = 7", "Customer.extend(Module.new { def authenticate_by(*) = 7\n def #{TOKEN}(*) = 7 })"]
    lost.each { |text| assert_empty keys - places(text).keys, text }
    assert_empty keys & places("class Order\n  def authenticate_by(*) = 7\nend").keys
  end
end
