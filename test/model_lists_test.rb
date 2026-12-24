# frozen_string_literal: true

require "test_helper"
require "sigfactory/rails/model_lists"

# Which models a text lists together, more than a checker can join.
class ModelListsTest < Minitest::Test
  MODELS = [*("A".."L").to_a, "Shop::M", "N"].freeze

  def found(code) = Sigfactory::ModelLists.found({ "db/x.rb" => "x = 1\n#{code}\n" }, MODELS)

  def test_a_long_list_names_each_model_in_it
    list = found("[A, B, C, D, E, F, G, # the small ones\n H, I, ::J, M].each { |one| one.all.select(:id) }")
    assert_equal [*("A".."J"), "Shop::M"], list.keys
    assert_equal ["db/x.rb:2"], list.values.uniq
  end

  def test_a_list_kept_in_a_constant_counts
    refute_empty found("MANY = [\n  # all of them\n  A, B, C, D, E, F, G, H, I, J, K\n].freeze")
  end

  def test_a_short_list_and_a_list_of_other_things_name_none
    ["[A, B, C, D, E, F, G, H, I, J]", "[A, B, C, D, E, F, G, H, I, J, Other]", "%w[A B C D E F G H I J K L]", "[1, 2]", "[A, B, C, D, E], [F, G, H, I, J, K]"].each { assert_empty found(_1), _1 }
  end
end
