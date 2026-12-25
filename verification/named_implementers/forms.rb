# A concern takes Coupon's record interface as its self. In each group but the first, code outside the model mixes that concern into another
# class, so no line may say that the interface stands for Coupon alone.
base = { "app/models/concerns/zpriced.rb" => "module Zpriced\n  extend ActiveSupport::Concern\n  def zcode = code\nend\n",
  "app/models/zplain.rb" => "class Zplain\n  def zone = 1\n  def code = 1\nend\n",
  "config/initializers/zmix.rb" => "" }
ways = {
  "right, the model alone" => {},
  "include" => { "app/models/zplain.rb" => "class Zplain\n  include Zpriced\n  def zone = 1\n  def code = 1\nend\n" },
  "include by send, a script" => { "lib/tasks/zmix.rake" => "task :zmix do\n  Zplain.send(:include, Zpriced)\nend\n" },
  "extend of one object" => { "app/models/zuser.rb" => "class Zuser\n  def go = Zplain.new.extend(Zpriced).zcode\nend\n" },
  "a name joined" => { "app/models/zuser.rb" => "class Zuser\n  def go = Zplain.new.extend(\"Zpri\#{\"ced\"}\".constantize).zcode\nend\n" },
  "a name from a list" => { "app/models/zuser.rb" => "class Zuser\n  def go = [Zpriced].each { |one| Zplain.include(one) }\nend\n" },
  "a class made in a def" => { "app/models/zuser.rb" => "class Zuser\n  def go = Class.new(Zplain) { include Zpriced }.new.zcode\nend\n" },
  "to_prepare" => { "config/initializers/zmix.rb" => "Rails.application.config.to_prepare { Zplain.include(Zpriced) }\n" },
  "bind_call" => { "app/models/zuser.rb" => "class Zuser\n  def go = Zpriced.instance_method(:zcode).bind_call(Zplain.new)\nend\n" },
  "in a test" => { "test/models/zplain_test.rb" => "require \"test_helper\"\nclass ZplainTest < ActiveSupport::TestCase\n  test(\"x\") { assert_equal 1, Zplain.new.extend(Zpriced).zcode }\nend\n" },
  "another model" => { "app/models/zorder.rb" => "class Zorder < ApplicationRecord\n  self.table_name = \"coupons\"\n  include Zpriced\nend\n" },
  "a class below the model" => { "app/models/zgift.rb" => "class Zgift < Coupon\nend\n" }
}
ways.map { |name, more| [name, base.merge(more), "Zplain"] }
