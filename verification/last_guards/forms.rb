# frozen_string_literal: true

# Ways around the guards that were added last: the objects a class keeps of itself, the hash that reaches an attribute writer, a value of the request, and what reload gives.
one = ->(name, files, owner = "Qq") { [name, files, owner] }
lid = ->(body, get, more = {}) { { "app/services/zlid.rb" => "class Zlid\n  attr_reader :zname\n  def initialize(zname) = @zname = zname\n#{body}end\n", "app/services/qq.rb" => "class Qq\n  def zget = #{get}\nend\n" }.merge(more) }
note = ->(call, more = {}) { { "app/models/zcard.rb" => "class Zcard < ApplicationRecord\n  self.table_name = \"customers\"\n  attr_accessor :znote\n  def zput = @znote = 1\n  def zread = @znote\nend\n", "app/services/qq.rb" => "class Qq\n  def zget = (#{call}).zread\n  def zctl = Zcard.new.tap(&:zput).zread\nend\n" }.merge(more) }
page = ->(body, get, more = {}) { { "app/controllers/zpages_controller.rb" => "class ZpagesController < ActionController::Base\n#{body}  def zget\n    params[:order_id] = \"5\"\n    #{get}\n  end\nend\n" }.merge(more) }
[
  one["own objects, control", lid["  ZALL = [new(\"a\")].freeze\n", "Zlid::ZALL.first.zname"]],
  one["own objects, two classes of values", lid["  ZALL = [new(\"a\"), new(1)].freeze\n", "Zlid::ZALL.last.zname"]],
  one["own objects, one of a class below", lid["  def ztwo = 1\n  ZALL = [new(\"a\")]\n", "Zlid::ZALL.last.ztwo", { "app/services/zlow.rb" => "class Zlow < Zlid\n  def ztwo = \"s\"\nend\n", "config/initializers/zz.rb" => "Rails.application.config.to_prepare { Zlid::ZALL << Zlow.new(\"b\") }\n" }]],
  one["own objects by a block", lid["  ZALL = %w[a b].map { new(_1) }.freeze\n", "Zlid::ZALL.first"]],
  one["a table of own objects, a key that is not there", lid["  ZALL = { a: new(\"a\") }.freeze\n", "Zlid::ZALL[:b]"]],
  one["a table of own objects with a default", lid["  ZALL = Hash.new(1).merge(a: new(\"a\")).freeze\n", "Zlid::ZALL[:b]"]],
  one["a list of classes", { "app/services/za.rb" => "class Za\n  def zv = 1\nend\n", "app/services/zb.rb" => "class Zb\n  def zv = \"s\"\nend\n", "app/services/qq.rb" => "class Qq\n  ZKINDS = [Za, Zb].freeze\n  def zget = ZKINDS.last.new.zv\n  def zkind = ZKINDS.find { _1.name == \"Zb\" }\n  def znone = ZKINDS.find { false }\nend\n" }],
  one["a list of one class and one below", { "app/services/za.rb" => "class Za\n  def self.zv = 1\nend\n", "app/services/zb.rb" => "class Zb < Za\n  def self.zv = \"s\"\nend\n", "app/services/qq.rb" => "class Qq\n  ZKINDS = [Za, Zb].freeze\n  def zget = ZKINDS.last.zv\n  def zkind = ZKINDS.first\nend\n" }],
  one["a writer, control", note["Zcard.new(name: \"a\").tap(&:zput)"]],
  one["a writer by create_with", note["Zcard.create_with(\"zno\" + \"te\" => \"s\").new(name: \"a\")"]],
  one["a writer by a hash of a list", note["Zcard.new([%w[znot e]].to_h { |a, b| [a + b, \"s\"] })"]],
  one["a writer by transform_keys", note["Zcard.new({ note: \"s\" }.transform_keys { |k| \"z\#{k}\" })"]],
  one["a writer by a query's block", note["Zcard.find_or_initialize_by(name: \"zq\") { |c| c.assign_attributes(JSON.parse('{\"znote\":\"s\"}')) }"]],
  one["a writer by a list of hashes", note["Zcard.new(JSON.parse('[{\"znote\":\"s\"}]').first)"]],
  one["a writer by insert into a hash later", note["Zcard.new({}.tap { |h| h.store([\"zno\", \"te\"].join, \"s\") })"]],
  one["a writer by the keys of a constant", note["Zcard.new(ZKEYS.index_with(\"s\"))", { "config/initializers/zz.rb" => "ZKEYS = [\"zno\" + \"te\"]\n" }]],
  one["a number of the request, control", { "app/controllers/zpages_controller.rb" => "class ZpagesController < ActionController::Base\n  def zget = params[:order_id].to_i\n  def ztwo = params[:zz].to_s\nend\n" }, "ZpagesController"],
  one["a number of the request, an upload", page["", "params[:order_id] = Rational(1, 2)\n    params[:order_id].to_i"], "ZpagesController"],
  one["a text of the request, an object", page["", "params[:order_id] = Zown.new\n    params[:order_id].to_s", { "app/services/zown.rb" => "class Zown\n  def to_s = \"a\".html_safe\n  def to_i = 1.5\nend\n" }], "ZpagesController"],
  one["reload, control", { "app/services/qq.rb" => "class Qq\n  def zget = Customer.first.reload\n  def ztwo = Customer.first.orders.reload\n  def zthree = Customer.first.reload.name\nend\n" }],
  one["reload of one object", { "app/services/qq.rb" => "class Qq\n  def zget = zmade.reload\n  def zmade = Customer.first.tap { |c| c.define_singleton_method(:reload) { 1 } }\n  def ztwo = Customer.first.reload\nend\n" }],
  one["lists by two targets, of records", { "app/services/qq.rb" => "class Qq\n  def initialize = (@zodd, @zeven = Customer.all.partition(&:email))\n  def zget = @zodd.tap { zput(@zodd) }\n  def zput(l) = l << 1\nend\n" }],
  one["a write in a pattern's branch, in a controller", { "app/controllers/zpages_controller.rb" => "class ZpagesController < ActionController::Base\n  def zget\n    zset\n    @zpage\n  end\n  def zset\n    case { a: 1 }\n    in { a: Integer } then @zpage = 1\n    end\n  end\n  def zlast = @zpage = \"s\"\nend\n" }, "ZpagesController"]
]
