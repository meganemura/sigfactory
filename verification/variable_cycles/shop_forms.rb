# frozen_string_literal: true

# Cycles of instance variables, and `find` with an id that may be nil. For shop_groups.rb of verification/constant_elements.
page = ->(body, more = {}) { { "app/services/zpage.rb" => "class Zpage\n#{body}end\n" }.merge(more) }
one = ->(name, body, more = {}) { [name, page[body, more], "Zpage"] }
start = "  def zstart = @zuser = Customer.first\n"
[
  one["control late", start + "  def zcopy = @zcopy = Customer.find(@zuser.id)\n  def zback = @zuser = @zcopy\n  def zval\n    zstart\n    zcopy\n    zback\n    @zcopy\n  end\n  def zval2 = zval && @zuser\n"],
  one["two writes on a line", start + "  def zcopy = @zcopy = Customer.new\n  def zback = (@zuser = @zcopy; @zuser = JSON.parse(\"1\"))\n  def zagain = @zcopy = @zuser\n  def zval\n    zstart\n    zcopy\n    zback\n    zagain\n    @zcopy\n  end\n"],
  one["two writes in a ternary", start + "  def zcopy = @zcopy = Customer.new\n  def zback(flag = false) = flag ? @zuser = @zcopy : @zuser = JSON.parse(\"1\")\n  def zagain = @zcopy = @zuser\n  def zval\n    zstart\n    zcopy\n    zback\n    zagain\n    @zcopy\n  end\n"],
  one["two writes on two lines", start + "  def zcopy = @zcopy = Customer.new\n  def zback\n    @zuser = @zcopy\n    @zuser = JSON.parse(\"1\")\n  end\n  def zagain = @zcopy = @zuser\n  def zval\n    zstart\n    zcopy\n    zback\n    zagain\n    @zcopy\n  end\n"],
  one["a hash whose keys are lost", "  def zstart = @zopts = { a: 1 }.merge(b: 2)\n  def zback = @zopts = @zcopy\n  def zcopy = @zcopy = @zopts\n  def zother = @zcopy = \"s\"\n  def zval\n    zstart\n    zcopy\n    @zcopy\n  end\n"],
  one["a literal hash with a key added", "  def zstart = @zopts = { a: 1, **zmore }\n  def zmore = { b: 2 }.merge(c: 3)\n  def zback = @zopts = @zcopy\n  def zcopy = @zcopy = @zopts\n  def zother = @zcopy = nil\n  def zfour = @zcopy = 4\n  def zval\n    zstart\n    zcopy\n    @zcopy\n  end\n"],
  one["a memo in the cycle", start + "  def zcopy = @zcopy ||= Customer.find(@zuser.id)\n  def zback = @zuser = @zcopy || JSON.parse(\"1\")\n  def zagain = @zcopy = @zuser\n  def zval\n    @zuser = nil\n    zback\n    zagain\n    @zcopy\n  end\n"],
  one["the write's own value comes late", start + "  def zcopy = @zcopy = zmake(@zuser)\n  def zmake(user) = zdeep(user)\n  def zdeep(user) = user ? user.name : :none\n  def zback = @zuser = @zcopy\n  def zval\n    @zuser = nil\n    zcopy\n    zback\n    @zuser\n  end\n"],
  one["a cycle through a module", "  include Zmix\n  def zback = @zuser = @zcopy\n  def zagain = @zcopy = @zuser\n  def zval\n    zodd\n    zagain\n    @zcopy\n  end\n", { "app/services/zmix.rb" => "module Zmix\n  def zstart = @zuser = Customer.first\n  def zcopy = @zcopy = Customer.new\n  def zodd = (@zuser = @zcopy; @zuser = JSON.parse(\"1\"))\nend\n" }],
  one["find nil", "  def za = Customer.find(Order.first.coupon_id)\n  def zb = Customer.all.find(nil)\n  def zc = Customer.first.orders.find(nil)\n  def zd = Customer.first.orders.load.find(nil)\n  def ze\n    Customer.find(nil)\n  rescue ActiveRecord::RecordNotFound\n    :none\n  end\n"],
  one["find extended by the association", "  def za = Customer.first.orders.find(zid)\n  def zid = Order.first.coupon_id\n", { "app/models/order_listing.rb" => "module OrderListing\n  def find(id) = id.nil? ? :none : super\nend\n" }],
  one["find of the model", "  def za = Zkid.find(zid)\n  def zid = Order.first.coupon_id\n", { "app/models/zkid.rb" => "class Zkid < ApplicationRecord\n  self.table_name = \"coupons\"\n  def self.find(id) = id.nil? ? :none : super\nend\n" }],
  one["find from an extended module", "  def za = Zkid.find(zid)\n  def zid = Order.first.coupon_id\n", { "app/models/zkid.rb" => "class Zkid < ApplicationRecord\n  extend Zlenient\n  self.table_name = \"coupons\"\nend\n", "app/models/zlenient.rb" => "module Zlenient\n  def find(id) = id.nil? ? :none : super\nend\n" }],
  one["find from the base class", "  def za = Coupon.find(zid)\n  def zid = Order.first.coupon_id\n", { "app/models/application_record.rb" => "class ApplicationRecord < ActiveRecord::Base\n  self.abstract_class = true\n  def self.find(id) = id.nil? ? :none : super\nend\n" }],
  one["find_with_ids replaced", "  def za = Coupon.find(zid)\n  def zid = Order.first.coupon_id\n", { "config/initializers/zz.rb" => "module Zfinds\n  def find_with_ids(*ids) = ids == [nil] ? :none : super\nend\nActiveRecord::Relation.prepend(Zfinds)\n" }],
  one["raise replaced", "  def za = Coupon.find(zid)\n  def zid = Order.first.coupon_id\n", { "config/initializers/zz.rb" => "class ActiveRecord::RecordNotFound\n  def self.new(*) = ActiveRecord::Rollback.exception\nend\n" }],
  one["extending", "  def za = Coupon.all.extending(Zlenient).find(zid)\n  def zid = Order.first.coupon_id\n", { "app/models/zlenient.rb" => "module Zlenient\n  def find(id) = id.nil? ? :none : super\nend\n" }],
  one["a find of a class that is no model", "  def za = find(zid)\n  def zb = find(1)\n  def zc = find(\"a\")\n  def zid = Order.first.coupon_id\n\n  private\n\n  def find(id) = id.to_s.empty? ? :none : id\n"],
]
