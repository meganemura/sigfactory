# frozen_string_literal: true

# What the contract gives the gem: the two finders of a model with a
# password give a record or nil, and each stands on the methods a relation
# forwards them with; it puts nothing on the pipeline's sheets.

require "minitest/autorun"
require_relative "../../../contract_case"
require_relative "password_finders"

class PasswordFindersTest < Minitest::Test
  include Contracts::ContractCase

  GIVES = Contracts::PasswordFinders.gives.to_h { [_1.fetch(:method), _1] }.freeze

  def test_the_gem_gets_the_record_or_nil
    assert_equal({ "%{model}::<<self#authenticate_by" => "(untyped attributes) -> ::%{model}?", "%{model}::<<self#find_by_%{attribute}_reset_token" => "(untyped token) -> ::%{model}?" },
                 GIVES.transform_values { _1.fetch(:type) })
  end

  # A relation runs the class's method, and so has its type.
  def test_each_stands_on_what_a_relation_forwards_with
    GIVES.each_value { assert_includes _1.fetch(:by), "ActiveRecord::Delegation::ClassSpecificRelation#method_missing" }
  end

  def test_it_writes_nothing_on_the_sheets
    text, report = written("password_finders", text: "class ::Parcel\nend\n", sources: {}, seen: { classes: Contracts::PasswordFinders::SEEN })
    assert_equal "class ::Parcel\nend\n", text
    refute report.key?(:unresolved)
  end
end
