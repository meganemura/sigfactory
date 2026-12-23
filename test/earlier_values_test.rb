# frozen_string_literal: true

require "test_helper"

# Which models some text reads a value from before a change of.
class EarlierValuesTest < Minitest::Test
  def found(code) = Sigfactory::EarlierValues.found({ "app/models/x.rb" => "x = 1\n#{code}\n" }, Shop.facts.models)

  def test_a_reader_of_a_value_from_before_a_change_names_its_models
    %w[status_was status_change status_in_database status_previously_was status_previous_change status_before_last_save status_change_to_be_saved saved_change_to_status].each do |name|
      ["order.#{name}", "order&.#{name}", "orders.map(&:#{name})", "alias before #{name}", name].each do |code|
        assert_equal "app/models/x.rb:2", found(code)["Order"], code
      end
    end
  end

  def test_an_alias_and_a_belongs_to_count_by_their_names
    assert_includes found("order.remark_was"), "Order"
    assert_includes found("order.customer_changed?"), "Order"
    assert_includes found("order.customer_previously_changed?"), "Order"
  end

  # Whether a column changed is a true or a false on any record.
  def test_what_gives_no_value_from_before_counts_for_nothing
    ["order.status", "order.status_changed?", "order.saved_change_to_status?", "order.will_save_change_to_status?", "order.status_was?", "order.other_was", "order.statuses_was", "order.was"].each do |code|
      refute_includes found(code), "Order", code
    end
  end

  def test_a_model_that_holds_no_such_name_is_left_alone
    refute_includes found("order.customer_changed?"), "Customer"
  end

  # The relation hands out its own list, so a change of it needs no writer.
  def test_a_place_that_may_read_the_list_of_chosen_columns
    ["rows.select_values.shift", "rows.public_send(:select_values)", "rows.public_send(\"\#{name}_values\")", "rows.values[:select] << :id", "rows.values.fetch(:select)", "rows.instance_variable_get(:@values)"].each do |code|
      assert_equal "a.rb:1", Sigfactory::EarlierValues.chosen_list({ "a.rb" => code }), code
    end
    ["rows.select(:id)", "rows.where_values", "row.values.each { p _1 }", "row[:selected]", "f.input :a, as: :select", "@values = 1", "my_select_values"].each do |code|
      assert_nil Sigfactory::EarlierValues.chosen_list({ "a.rb" => code }), code
    end
  end
end
