# frozen_string_literal: true

# `find` whose body, or a method it calls, is replaced: with an id that is there, and with nil.
form = ->(name, text) { [name, { "app/services/zpage.rb" => "class Zpage\n  def za = Coupon.all.find(1)\n  def zb = Coupon.find(Order.first.coupon_id)\nend\n", "config/initializers/zz.rb" => text }, "Zpage"] }
[
  form["find_with_ids for every id", "module Zfinds\n  def find_with_ids(*ids) = :none\nend\nActiveRecord::Relation.prepend(Zfinds)\n"],
  form["find of Relation for every id", "module Zfinds\n  def find(*ids) = :none\nend\nActiveRecord::Relation.prepend(Zfinds)\n"],
  form["find of Relation for nil", "module Zfinds\n  def find(*ids) = ids == [nil] ? :none : super\nend\nActiveRecord::Relation.prepend(Zfinds)\n"],
  form["find of Base for nil", "module Zfinds\n  def find(*ids) = ids == [nil] ? :none : super\nend\nActiveRecord::Base.extend(Zfinds)\n"],
  form["raise_record_not_found_exception!", "module Zfinds\n  def raise_record_not_found_exception!(*) = :none\nend\nActiveRecord::Relation.prepend(Zfinds)\n"],
]
