z = "class Zthing < ApplicationRecord\n  attribute :odd, :date\nend\n"
right = {
 "gone" => "Time.now - Time.current", "less" => "Time.now < Time.current", "dated" => "Time.now >= DateTime.now", "minus_dt" => "Time.now - DateTime.now",
 "either" => "Time.now < (rand > 2 ? Time.now : Time.current)", "num" => "1 < 1.day", "flo" => "1.5 > 1.day", "rat" => "Rational(1, 2) < 1.day", "bigd" => "BigDecimal(\"1\") <= 1.day",
 "two" => "[Time.now < Time.current, Time.now > Time.current]", "between" => "Time.now - Time.current > 5.minutes", "len" => "Time.now - 5.minutes",
 "rec" => "Time.now < Zthing.new(at: Time.now).at.to_time", "at" => "Time.now - (Zthing.new(at: Date.today).at || Time.now)", "sub" => "Time.at(1) - Time.zone.now", "local" => "(t = Time.now; u = Time.current; u2 = t - u; u2)",
 "big_minus" => "BigDecimal(\"1\") + 1.day"
}
wrong = {
 "w_date" => "Time.now < Date.today", "w_minus" => "Time.now - Date.today", "w_text" => "Time.now < \"a\"", "w_nil" => "Time.now < (rand > 2 ? Time.now : nil)", "w_nilz" => "Time.now < Zthing.new.at", "w_nilm" => "Time.now - Zthing.new.at",
 "w_int" => "Time.now < 5", "w_len" => "Time.now < 5.minutes", "w_big" => "Time.now - Time.current < Time.now", "w_maybe" => "Time.now < (rand > 2 ? Time.current : Date.today)",
 "w_plus" => "Time.now + Time.current", "w_same" => "[Time.now < Time.current, Time.now < Date.today]", "w_same2" => "[Time.now - Time.current, Time.now - Date.today]", "w_cross" => "[Time.now - Time.current, Time.now < \"a\"]",
 "w_div" => "1.divmod(1.day)", "w_eq" => "1 & 1.day", "w_cmp" => "Time.now.between?(Time.current, 5)", "w_clamp" => "1.clamp(1.day, 2.days)", "w_miss" => "(Time.now - Time.current).no_such", "w_miss2" => "(Time.now < Time.current).no_such",
 "w_datelt" => "Date.today < Time.current", "w_dtlt" => "Time.now < Zthing.new.odd", "w_iv" => "Time.now - (Time.current - 1)",
 "w_cplx" => "Complex(1, 2) < 1.day", "w_str" => "\"a\" < 1.day", "w_step" => "1.upto(1.day).to_a.size", "w_durnil" => "1 < (rand > 2 ? 1.day : nil)"
}
cols = {
 "day_text" => "Zthing.new(day: \"x\")", "day_int" => "Zthing.new(day: 5)", "day_day" => "Zthing.new(day: 1.day)", "at_text" => "Zthing.new(at: \"x\")", "at_int" => "Zthing.new(at: 5)", "clock_date" => "Zthing.new(clock: Date.today)", "whole_f" => "Zthing.new(whole: 1.5)", "cost_text" => "Zthing.new(cost: \"1\")", "cost_rat" => "Zthing.new(cost: Rational(1, 3))", "ratio_text" => "Zthing.new(ratio: \"1\")",
 "ok_day" => "Zthing.new(day: Time.current)", "ok_at" => "Zthing.new(at: Date.today)", "ok_cost" => "Zthing.new(cost: 1.5)", "ok_ratio" => "Zthing.new(ratio: BigDecimal(\"1\"))",
 "up_at" => "Zthing.create!.update_columns(at: Date.today)", "up_ok" => "Zthing.create!.update_columns(at: Time.now, day: Time.now, cost: 1.5)", "up_hash" => "Zthing.create!.update_columns({ at: Date.today })", "ok_where" => "Zthing.where(day: Time.now..Time.current).to_a", "ok_list" => "Zthing.where(day: [Time.now, Date.today, nil]).to_a", "ok_cost_r" => "Zthing.where(cost: 1.5..2.5).to_a", "ok_from" => "Zthing.new(day: Date.today).day_changed?(to: Time.now)", "ok_from2" => "Zthing.new(cost: 1.5).cost_changed?(to: 1.5)", "ok_not" => "Zthing.where.not(at: Date.today).to_a", "ok_endless" => "Zthing.where(at: Date.today..).to_a", "ok_up" => "Zthing.where(id: 0).update_all(day: Time.now)",
 "rd1" => "Zthing.new(day: Time.now).day&.hour", "rd2" => "Zthing.new(at: Date.today).at&.no_such"
}
params = "class Zpar < Zthing\n  def go = [stamp(Time.now), stamp2(Time.current), kept(Date.today), kept2(1.5)]\n  def put(v) = self.day = v\n  def last = [due(Time.now), due(Date.today)].last\n  def first = due(Time.now)\n  def cost_of = price(1.5)\n  def cost_op = price2(BigDecimal(\"1\"))\n  private\n  def stamp(v)\n    self.day = v\n    v\n  end\n  def stamp2(v)\n    self.at = v\n    at\n  end\n  def kept(v)\n    self.day = v\n    day\n  end\n  def kept2(v)\n    self.cost = v\n    cost\n  end\n  def due(v) = (self.day = v)\n  def price(v) = (self.cost ||= v)\n  def price2(v)\n    x = (self.ratio = v)\n    x\n  end\nend\n"
wrap = "class Zwri < Zthing\n  def initialize(*) = super\n  def a = (self.day = Time.now)\n  def b = (self.day ||= Time.now)\n  def c = (self.day ||= Time.now; day)\n  def d = (self.cost ||= 1.5)\n  def e = (self.cost += 1.5; cost)\n  def f\n    self.day = at = Time.now\n    at\n  end\n  def g = (self.at, self.day = Date.today, Time.now; [at, day])\n  def h = (self.at &&= Date.today; at)\n  def i = (write_attribute(:day, Time.now); day)\n  def j = (self[:day] = Time.now; day)\n  def k = self[:day] = Time.now\n  def l = public_send(:day=, Time.now)\n  def m = assign_attributes(day: Time.now)\n  def n = (update_columns(day: Time.now); day)\n  def o = tap { |x| x.day = Time.now }.day\n  def p = (@k = self.day = Time.now; @k)\n  def q = day_change_to_be_saved\n  def r = (self.day = Time.now; q&.last)\nend\n"
mk = ->(h) { "class Zuse\n" + h.map { |n, v| "  def #{n} = #{v}\n" }.join + "end\n" }
m = { "app/models/zthing.rb" => z }
[["right", m.merge("app/models/zuse.rb" => mk.(right)), "Zuse"], ["wrong", m.merge("app/models/zuse.rb" => mk.(wrong)), "Zuse"], ["cols", m.merge("app/models/zuse.rb" => mk.(cols)), "Zuse"],
 ["params", m.merge("app/models/zpar.rb" => params), "Zpar"], ["wrap", m.merge("app/models/zwri.rb" => wrap), "Zwri"]]
