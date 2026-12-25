# frozen_string_literal: true

# Where the list that `create(rows)` gives goes next: a variable, an
# argument, a block, a list. Each form has a class of its own. The rows come
# from JSON, so no type says that they are a list. In the form of bin/probe.
FORMS = {
  "zka" => ["  def go(rows) = @kept = Coupon.create(rows)\n  def seen = @kept\n", "@kept"],
  "zkb" => ["  def go(rows)\n    made = Coupon.create(rows)\n    @kept = made\n  end\n  def seen = @kept\n", "@kept"],
  "zkc" => ["  def go(rows) = zz_take(Coupon.create(rows))\n  def seen = @kept\n  private def zz_take(one) = @kept = one\n", "@kept"],
  "zkd" => ["  def go(rows) = Coupon.create(rows).tap { |one| @kept = one }\n  def seen = @kept\n", "@kept"],
  "zke" => ["  def go(rows) = @kept = [Coupon.create(rows)]\n  def seen = @kept.first\n", "@kept"],
  "zkf" => ["  def go(rows) = @kept = { one: Coupon.create(rows) }\n  def seen = @kept[:one]\n", "@kept"],
  "zkg" => ["  attr_accessor :kept\n  def go(rows) = self.kept = Coupon.create(rows)\n  def seen = kept\n", "@kept"],
  "zkh" => ["  def go(rows)\n    @kept = nil\n    @kept ||= Coupon.create(rows)\n  end\n  def seen = @kept\n", "@kept"],
  "zki" => ["  def go(rows) = (@kept, @other = Coupon.create(rows), 1)\n  def seen = @kept\n", "@kept"],
  "zkj" => ["  def go(rows) = [rows].each { |one| @kept = Coupon.create(one) }\n  def seen = @kept\n", "@kept"],
  "zkk" => ["  def go(rows) = [rows].each { @kept = Order.new.line_items.build(_1) }\n  def seen = @kept\n", "@kept"],
  "zkl" => ["  def go(rows) = @kept = zz_make(rows)\n  def seen = @kept\n  private def zz_make(rows) = Coupon.create(rows)\n", "@kept"],
  "zkm" => ["  def go(rows) = @kept = Coupon.create({ code: \"a\" })\n  def seen = @kept\n", "right"]
}.to_h { |word, (body, kind)| [word, [body.gsub("kept", "#{word}kept"), kind]] }.freeze
SHOP = { "write" => FORMS.to_h { |word, (body, _)| ["app/models/#{word}_box.rb", "class #{word.capitalize}Box\n#{body}end\n"] }.merge("app/models/zk_all.rb" => "class ZkAll\n  def go\n#{FORMS.keys.map { "    #{_1.capitalize}Box.new.go(JSON.parse(\"[]\"))\n" }.join}  end\nend\n") }.freeze
RECORD = "Instance[%w[Coupon ApplicationRecord ActiveRecord::Base Object Kernel BasicObject]]"
CASES = FORMS.flat_map do |word, (_, kind)|
  value = kind == "right" ? RECORD : "[]"
  ivar = { "zke" => "[[]]", "zkf" => "{ one: [] }" }.fetch(word, value)
  [["#{word}#{", right" if kind == "right"}", nil, value, "#{word.capitalize}Box#seen"], ["#{word}#{", right" if kind == "right"}, the variable", nil, ivar, "#{word.capitalize}Box@#{word}kept"]]
end.freeze
