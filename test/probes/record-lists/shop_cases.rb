# frozen_string_literal: true

# A record and a query are no list, so a def that changes a list beside one
# still counts for the list. The values are what a run of Active Record 8.1
# gives.
# [name, nil, run-time value, target]
BODIES = {
  "l0" => ["l = [1]; Coupon.all.each { |c| l << \"x\" if c }; l << \"x\"; l.last", '"x"'],
  "l1" => ["l = [1]; a = Coupon.all.then { l }; a << \"x\"; l.last", '"x"'],
  "l2" => ["l = [1]; Coupon.new.replace(l); l.last", '"x"'],
  "l3" => ["l = [1]; a = Coupon.new.passed(l); a << \"x\"; l.last", '"x"'],
  "l4" => ["l = [1]; Coupon.all.inject(l) { |m, _c| m << \"x\" }; l << \"x\"; l.last", '"x"'],
  "l5" => ["r = Coupon.all; a = r.to_a; b = a; b << \"x\"; a.last", '"x"'],
  "l6" => ["c = Coupon.new; c.push(1); l = [1]; m = l; m.push(\"x\"); l.last", '"x"'],
  "l7" => ["c = Coupon.new; c.kept; l = [c.kept]; l.first << \"x\"; c.kept.last", '"x"'],
  "l8" => ["Coupon.new.go", '"x"'],
  "l9" => ["l = [1]; Coupon.all.select { |_c| l }; m = l; m << \"x\"; l.last", '"x"'],
  "l10" => ["l = [Coupon.new]; r = Coupon.all.select { |c| c }; l.concat(r); l << \"x\"; l.last", '"x"'],
  "l11" => ["r = Coupon.all.select { |c| c.kept }; r << \"x\"; r.last", '"x"'],
  "l12" => ["c = Coupon.new; c.kept << \"x\"; Coupon.all.any? { |_| c.kept }; c.kept.last", '"x"'],
  "l13" => ["l = [1]; r = Coupon.all.select { |c| c.kept }; Coupon.new.replace(r); r.size", "1"]
}.freeze
SHOP = {
  "insert" => [
    ["app/models/coupon.rb", "  include Labelled", <<~RUBY.gsub(/^(?=.)/, "  ")],
      def replace(list) = list << "x"
      def push(value) = value
      def passed(list) = list
      def kept = @kept ||= [1]
      def go = (a = self.inner; a << "x"; @inner.last)
      private def inner = @inner ||= [1]

    RUBY
    ["app/models/customer.rb", "  normalizes :email", "#{BODIES.map { |name, (body, _)| "  def #{name} = (#{body})\n" }.join}\n"]
  ]
}.freeze
CASES = BODIES.map { |name, (body, value)| ["#{name} #{body}", nil, value, "Customer##{name}"] }.freeze
