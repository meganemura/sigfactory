# frozen_string_literal: true

# Readers of CurrentAttributes whose writers pass the record that create! gives. In the form of
# bin/probe. An id of the type ::Order::Id prints a false HOLE.
SHOP = { "config" => "\nSigfactory.infer_types = true\n", "write" => {
 "app/models/current.rb" => "class Current < ActiveSupport::CurrentAttributes\n  attribute :made, :found, :late, :saved, :other\nend\n",
 "app/controllers/cu_controller.rb" => "class CuController < ActionController::Base\n  def made = Current.made = Order.create!\n  def found\n    Current.found = Order.create!\n    Current.found = Order.first\n  end\n  def other\n    Current.other = Order.create!\n    Current.other = Coupon.create!\n  end\nend\n",
 "app/models/cu_reads.rb" => "class CuReads\n  def made = Current.made\n  def made_id = Current.made&.id\n  def sure = Current.made ? Current.made.id : 1\n  def found = Current.found\n  def found_id = Current.found&.id\n  def other = Current.other\n  def handed(one = Current.made) = one\n  def go = handed\n  def list = [Current.made].compact.map(&:id)\nend\n" } }
CASES = [["made", nil, "nil", "CuReads#made"], ["made id", nil, "1", "CuReads#made_id"], ["sure", nil, "1", "CuReads#sure"], ["found", nil, "nil", "CuReads#found"], ["found id", nil, "1", "CuReads#found_id"], ["other", nil, "nil", "CuReads#other"], ["handed", nil, "nil", "CuReads#handed"], ["list", nil, "[1]", "CuReads#list"]]
