# frozen_string_literal: true

# What the contract gives the gem: the class of each object and the
# variable it is kept in. It puts nothing on the pipeline's sheets.

require "minitest/autorun"
require_relative "../../../contract_case"
require_relative "arel_builders"

class ArelBuildersTest < Minitest::Test
  include Contracts::ContractCase

  def test_each_reader_names_its_class_and_its_variable
    assert_equal [["ActiveRecord::Core::ClassMethods#arel_table", "() -> ::Arel::Table", "@arel_table"],
      ["ActiveRecord::QueryMethods#arel", "(?untyped) -> ::Arel::SelectManager", "@arel"]],
      Contracts::ArelBuilders.gives.map { _1.values_at(:method, :type, :keeps) }
  end

  def test_it_writes_nothing_on_the_sheets
    text, report = written("arel_builders", text: "class ::Parcel\nend\n", sources: {}, seen: Contracts::ArelBuilders::SEEN)
    assert_equal "class ::Parcel\nend\n", text
    refute report.key?(:unresolved)
  end
end
