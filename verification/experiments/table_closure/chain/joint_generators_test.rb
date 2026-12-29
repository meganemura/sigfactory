# frozen_string_literal: true

require "minitest/autorun"
require_relative "joint_generators"

class JointGeneratorsTest < Minitest::Test
  def test_lexical_names_and_literal_symbols_only
    scan = Chain::JointGenerators.allocate
    names = Set.new
    scan.instance_variable_set(:@declarations,names)
    tree = Prism.parse("module Shop; class Order; scope :ready, -> { all }; scope name, body; other.attribute :x; end; end")
    scan.declarations(tree.value,nil)
    assert_equal Set[["::Shop::Order",:scope,"ready"]],names
  end
end
