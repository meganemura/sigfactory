# frozen_string_literal: true

# What may put another record, or a nil, behind a variable after `if @order.save`. Each method runs on a new object; the checker should keep its line where Ruby raises.
ok = "note: \"a\", customer: Customer.first || Customer.create!(name: \"a\", email: \"a@example.com\")"
b = {
  "control" => "1",
  "accessor" => "self.za = Order.new",
  "accessor_two" => "self.zb, x = Order.new, 1",
  "accessor_or" => "self.zc &&= Order.new",
  "accessor_tap" => "tap { |s| s.zd = Order.new }",
  "a_target" => "(@ze, x = Order.new, 1)",
  "a_for" => "for @zf in [Order.new] do 1 end",
  "a_rescue" => "(raise \"x\" rescue nil); begin; raise \"x\"; rescue => @zg; end; @zg = Order.new",
  "a_pattern" => "{ a: Order.new } => { a: }; @zh = a",
  "to_nil" => "@zi.created_at = nil",
  "to_nil_two" => "@zj.assign_attributes(created_at: nil)",
  "to_nil_index" => "@zk[:created_at] = nil",
  "to_nil_name" => "x = @zl; x.created_at = nil",
  "to_nil_send" => "@zm.public_send(\"created_at=\", nil)",
  "a_block" => "[1].each { zother_n }",
  "a_lambda" => "ZW.call(self)",
  "by_proc" => "zsetter.call",
  "a_method" => "zrun_q",
  "by_setter_name" => "%w[zr].each { |n| public_send(\"\#{n}=\", Order.new) }",
  "instance_values" => "instance_exec { @zs = Order.new }"
}
body = b.each_with_index.map { |(name, way), i| v = "@z#{("a".."z").to_a[i - 1]}"; v = "@zctl" if i.zero?
  "  def m_#{name}\n    #{v} = Order.new(#{ok})\n    if #{v}.save\n      #{way}\n      #{v}.created_at.to_date\n    end\n  end\n" }.join
names = %w[za zb zc zd zo zr]
[["saves", { "app/services/qq.rb" => "class Qq\n  attr_accessor #{names.map { ":#{_1}" }.join(", ")}\n#{body}  def zother_n = @zn = Order.new\n  def zsetter = -> { @zp = Order.new }\n  def zrun_q = zdeep\n  def zdeep = @zq = Order.new\nend\n", "app/services/zw.rb" => "ZW = ->(o) { o.zo = Order.new }\n" }, "Qq"]]
