# The value of an assignment that calls a method.
one = ->(body, run = "CASE.new.go(value)") { ["CASE#go", "class CASE\n#{body.gsub(/^/, "  ")}\nend\n", run, {}] }
PUT = "\ndef put=(v)\n  v.nil?\nend\ndef put = nil\ndef []=(*a)\n  a.size\nend\ndef [](k) = nil"
FORMS = {
  "control needs" => one["def go(x) = x.name"], "control any" => one["def go(x) = x ? 1 : 2"],
  "control, the value dropped" => one["def go(x)\n  self.put = x\n  1\nend#{PUT}"],
  "an or-write" => one["def go(x) = (self.put ||= x).name#{PUT}"],
  "an and-write" => one["def go(x) = (self.put &&= x).name.to_s#{PUT.sub("def put = nil", "def put = 1")}"],
  "an operator write" => one["def go(x) = (self.put += x)#{PUT.sub("def put = nil", "def put = 1")}"],
  "an index or-write" => one["def go(x) = (self[1] ||= x).name#{PUT}"],
  "a write of two" => one["def go(x)\n  y = (self.put, z = x, 1)\n  y.first.name\nend#{PUT}"],
  "a write of two that ends" => one["def go(x) = ask(x).first.name\ndef ask(x)\n  self.put, z = x, 1\nend#{PUT}"],
  "a key, asked after" => one["def go(x)\n  y = (self[x] = 1)\n  y.succ\nend#{PUT}"],
  "two keys" => one["def go(x) = (self[1, 2] = x).name#{PUT}"],
  "a list assigned" => one["def go(x) = (self.put = [x]).first.name#{PUT}"],
  "a list with a comma" => one["def go(x) = (self.put = x, 1).first.name#{PUT}"],
  "a splat assigned" => one["def go(x) = (self.put = *x).first.name#{PUT}"],
  "a chain" => one["def go(x) = (self.put = self[1] = x).name#{PUT}"],
  "given back, assigned" => one["def go(x) = (self.put = ask(x)).name\ndef ask(x) = x#{PUT}"],
  "a test assigned" => one["def go(x) = (self.put = x || 1).name#{PUT}"],
  "a ternary assigned" => one["def go(x) = (self.put = (rand < 2 ? x : 1)).name#{PUT}"],
  "an early return" => one["def go(x) = ask(x).name\ndef ask(x)\n  return self.put = x if x\n  1\nend#{PUT}"],
  "a flag" => ["CASE#go", "class CASE\n  def go(x, full: false) = full ? (self.put = x).name : 1#{PUT.gsub("\n", "\n  ")}\nend\n", "CASE.new.go(value, full: true)", {}],
  "a local of a local" => one["def go(x)\n  y = z = (self.put = x)\n  z.name\nend#{PUT}"],
  "another object" => one["def go(x) = (CASE.new.put = x).name#{PUT}"],
  "a block" => one["def go(x) = [1].map { self.put = x }.first.name#{PUT}"],
  "a string" => one["def go(x) = \"\#{(self.put = x).name}\"#{PUT}"],
  "a rescue" => one["def go(x) = ((self.put = x) rescue 1).name#{PUT}"],
}.freeze
