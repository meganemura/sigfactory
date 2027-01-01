# frozen_string_literal: true

require_relative "test_helper"
require_relative "../lib/sigfactory/rails/mutable_enums"

class MutableEnumsTest < Minitest::Test
  def changed(source)
    model = Struct.new(:enums).new(%w[status role].map { Struct.new(:attribute).new(_1) })
    Sigfactory::MutableEnums.found({ "report.rb" => source }, [model])
  end

  def test_strings_held_by_records_and_dirty_tracking
    [
      'row.status&.replace("other")',
      'name = row.status; name << "x"',
      'row.status_change&.last&.clear',
      'row.saved_change_to_status[1].upcase!',
      'name = +"paid"; row[:status] = name; name.clear',
      'name = +"paid"; Order.new(status: name); name.replace("other")',
      'name = +"paid"; row.update!("status" => name); name.clear',
      'name = +"paid"; other = name; row.status = other; name.replace("other")'
    ].each do |source|
      assert_equal({ "mutable enum status" => "report.rb" }, changed(source), source)
    end
  end

  def test_a_local_in_another_method_is_a_different_string
    assert_empty changed("def a(row); value = row.status; end; def b(value); value.clear; end")
  end

  def test_copying_and_reading_do_not_change_the_enum
    assert_empty changed('name = +"paid"; log(status: name); name.clear')
    ['row.status&.dup&.clear', 'row.status = "paid"', 'other.clear; row.status', 'row.status&.upcase'].each do |source|
      assert_empty changed(source), source
    end
  end
end
