# A second round for the built rule, in the form of built_forms.rb. SECOND=1
# runs these. The ones named `harmless` work, and a finding on one that the
# check did not have before is a false one (NEW in the report).
nil_one = "CaseN.create!(customer_id: 1)"
hand = ->(body) { "class Hand\n  def handN(o)\n    #{body}\n  end\nend\ndef go\n  if coupon\n    Hand.new.handN(self)\n    coupon.code\n  end\nend" }
said = ->(body) { "def giftedN? = #{body}\ndef go\n  if giftedN? then coupon.code end\nend" }
test = ->(cond) { "def go\n  if #{cond}\n    coupon.code\n  end\nend" }
SECOND_FORMS = [
  # A modifier's test
  ["control: modifier if", "def go = (coupon.code if coupon&.percent)", WITH],
  ["control: modifier if, a method", "def giftedN? = coupon.present?\ndef go\n  coupon.code if giftedN?\nend", WITH],
  ["control: modifier unless", "def go\n  coupon.code unless coupon.nil?\nend", WITH],
  ["modifier: unless with a safe call", "def go\n  coupon.code unless coupon&.percent\nend", nil_one],
  ["modifier: a change in the body", "def go\n  (self.coupon = nil; coupon.code) if coupon&.percent\nend", WITH],
  ["modifier: a change in the test", "def go\n  coupon.code if coupon&.percent && (self.coupon = nil).nil?\nend", WITH],
  ["modifier: begin end while", "def go\n  begin\n    coupon.code\n  end while coupon&.percent\nend", nil_one],
  ["modifier: while, changed in the body", "def go\n  (coupon.code; self.coupon_id = nil; coupon.code) while coupon&.percent\nend", WITH],
  ["modifier: around a modifier", "def go\n  ((self.coupon = nil if customer_id); coupon.code) if coupon&.percent\nend", WITH],
  ["modifier: an earlier read", "def go\n  a = coupon.code; b = a if coupon&.percent\n  b\nend", nil_one],

  # What the test says when the reader is nil
  ["test: != of a value", test.("coupon&.percent != 5"), nil_one],
  ["test: .nil? of a safe call", test.("coupon&.percent.nil?"), nil_one],
  ["test: == nil", test.("coupon&.percent == nil"), nil_one],
  ["test: to_i compared", test.("coupon&.percent.to_i < 5"), nil_one],
  ["test: a not", test.("!coupon&.percent"), nil_one],
  ["test: blank?", test.("coupon&.percent.blank?"), nil_one],
  ["test: an or with a default", test.("(coupon&.percent || 1) > 0"), nil_one],
  ["test: a negated equality", test.("!(coupon&.percent == 5)"), nil_one],
  ["control: a second safe call", test.("coupon&.percent&.positive?"), WITH],
  ["control: ==", test.("coupon&.percent == 1"), WITH],
  ["control: a case", "def go\n  case\n  when coupon&.percent then coupon.code\n  end\nend", WITH],

  # What the method of the test says
  ["method: != nil of a value", said.("coupon&.code != 'x'"), nil_one],
  ["method: blank?", said.("coupon.blank?"), nil_one],
  ["method: an or", said.("(coupon.present? || customer_id)"), nil_one],
  ["method: a negation", said.("!coupon.present?"), nil_one],
  ["method: an early return", "def giftedN?\n  return true if customer_id\n  coupon.present?\nend\ndef go\n  if giftedN? then coupon.code end\nend", nil_one],
  ["method: a rescue", "def giftedN?\n  raise 'x' if customer_id\n  coupon.present?\nrescue RuntimeError\n  true\nend\ndef go\n  if giftedN? then coupon.code end\nend", nil_one],
  ["method: an ensure that returns", "def giftedN?\n  coupon.present?\nensure\n  return true\nend\ndef go\n  if giftedN? then coupon.code end\nend", nil_one],
  ["method: a memo kept over a change", "def giftedN? = (@giftedN ||= coupon.present?)\ndef go\n  giftedN?\n  self.coupon = nil\n  if giftedN? then coupon.code end\nend", WITH],
  ["method: a memo with a defined?", "def giftedN?\n  return @giftedN if defined?(@giftedN)\n  @giftedN = coupon.present?\nend\ndef go\n  giftedN?\n  self.coupon = nil\n  if giftedN? then coupon.code end\nend", WITH],
  ["method: asked of another record", "attr_accessor :twinN\ndef giftedN? = coupon.present?\ndef go\n  if twinN.giftedN? then coupon.code end\nend", "CaseN.create!(customer_id: 1).tap { |o| o.twinN = #{WITH} }"],
  ["method: a parameter of the reader's name", "def giftedN?(coupon) = coupon.present?\ndef go\n  if giftedN?(1) then coupon.code end\nend", nil_one],
  ["method: a safe call on it", "attr_accessor :twinN\ndef giftedN? = coupon.present?\ndef go\n  if twinN&.giftedN? then coupon.code end\nend", "CaseN.create!(customer_id: 1).tap { |o| o.twinN = #{WITH} }"],
  ["method: a module prepended later", "def giftedN? = coupon.present?\ndef go\n  if giftedN? then coupon.code end\nend\nmodule Loud\n  def giftedN? = true\nend\ndef self.louden = prepend(Loud)", "(CaseN.louden; CaseN.create!(customer_id: 1))"],
  ["method: a def on the object, in the app", "def giftedN? = coupon.present?\ndef go\n  if giftedN? then coupon.code end\nend\ndef self.loud(o)\n  def o.giftedN? = true\n  o\nend", "CaseN.loud(CaseN.create!(customer_id: 1))"],
  ["reader: another value each time", "def coupon = ((@n = @n.to_i + 1) == 1 ? super : nil)\ndef go\n  if coupon&.percent then coupon.code end\nend", WITH],
  ["reader: a subclass gives another", "def go\n  if coupon&.percent then coupon.code end\nend\nclass Sub < CaseN\n  def coupon = ((@n = @n.to_i + 1) == 1 ? Coupon.new(percent: 1) : nil)\nend", "CaseN::Sub.create!(customer_id: 1)"],

  # A change between, another way
  ["between: a method object", "def dropN = self.coupon = nil\ndef go\n  drop = method(:dropN)\n  if coupon&.percent\n    drop.call\n    coupon.code\n  end\nend", WITH],
  ["between: a proc handed to each", "def go\n  drop = proc { self.coupon = nil }\n  if coupon&.percent\n    [1].each(&drop)\n    coupon.code\n  end\nend", WITH],
  ["between: a lambda in a variable", "def go\n  @drop = -> { self.coupon = nil }\n  if coupon&.percent\n    @drop.call\n    coupon.code\n  end\nend", WITH],
  ["between: a block given to the method", "def runN\n  if coupon&.percent\n    yield\n    coupon.code\n  end\nend\ndef go = runN { self.coupon = nil }", WITH],
  ["between: a keyword argument", "class Hand\n  def handN(o:) = o.coupon = nil\nend\ndef go\n  if coupon&.percent\n    Hand.new.handN(o: self)\n    coupon.code\n  end\nend", WITH],
  ["between: a splat", "class Hand\n  def handN(*os) = os.first.coupon = nil\nend\ndef go\n  if coupon&.percent\n    Hand.new.handN(self)\n    coupon.code\n  end\nend", WITH],
  ["between: in a list", "class Hand\n  def handN(os) = os.each { |o| o.coupon = nil }\nend\ndef go\n  if coupon&.percent\n    Hand.new.handN([self])\n    coupon.code\n  end\nend", WITH],
  ["between: kept in new, called later", "class Hand\n  def initialize(o) = @o = o\n  def handN = @o.coupon = nil\nend\ndef go\n  if coupon&.percent\n    Hand.new(self).handN\n    coupon.code\n  end\nend", WITH],
  ["between: another local of it", "class Hand\n  def handN(o)\n    p = o\n    p.coupon = nil\n  end\nend\ndef go\n  if coupon&.percent\n    Hand.new.handN(self)\n    coupon.code\n  end\nend", WITH],

  # Findings the check did not have before
  ["harmless: handed on, one of two methods of a name", "class Hand\n  def callN(o) = o.note.to_s\nend\nclass Clear\n  def callN(o) = o.coupon = nil\nend\ndef go\n  if coupon\n    Hand.new.callN(self)\n    coupon.code\n  end\nend", WITH],
  ["harmless: handed on, only read", hand.("o.note.to_s + o.status"), WITH],
  ["harmless: handed on, a method of the app read", "def labelN = \"\#{status} \#{customer_id}\"\n#{hand.("o.labelN")}", WITH],
  ["harmless: handed on, another column written", hand.("o.note = 'x'"), WITH],
  ["harmless: handed on, update of another column", hand.("o.update!(note: 'x')"), WITH],
  ["harmless: handed on, saved", hand.("o.save!"), WITH],
  ["harmless: handed on, touched", hand.("o.touch"), WITH],
  ["harmless: handed on, its rows read", hand.("o.class.where(id: o.id).count"), WITH],
  ["harmless: handed on, kept", hand.("@o = o"), WITH],
  ["harmless: handed on, handed on", hand.("[o].map { |x| x.note }"), WITH],
  ["harmless: handed on, put in a list", hand.("(@all ||= []) << o"), WITH],
  ["harmless: handed on, compared", hand.("o == self"), WITH],
  ["harmless: handed on, errors", hand.("o.errors.add(:note, 'x')"), WITH],
  ["harmless: update! of self", "def go\n  if coupon\n    update!(note: 'x')\n    coupon.code\n  end\nend", WITH],
  ["harmless: a list of writers", "def go\n  if coupon\n    self.note, self.status = 'a', 'paid'\n    coupon.code\n  end\nend", WITH],
  ["harmless: ||= on the reader", "def go\n  if coupon\n    self.coupon ||= Coupon.first\n    coupon.code\n  end\nend", WITH],
  ["harmless: a kept block that reads", "def go\n  show = -> { note.to_s }\n  if coupon\n    show.call\n    coupon.code\n  end\nend", WITH],
  ["harmless: a kept block of the other branch", "def go\n  drop = -> { self.coupon = nil }\n  if coupon\n    coupon.code\n  else\n    drop.call\n  end\nend", WITH],
  ["harmless: a change in the other branch", "def go\n  if coupon.nil?\n    self.coupon = Coupon.first\n  else\n    coupon.code\n  end\nend", WITH],
  ["harmless: modifier if", "def go\n  coupon.code if coupon\nend", WITH],
  ["harmless: modifier if, two reads", "def go\n  note.to_s + coupon.code if coupon && coupon.percent\nend", WITH],
  ["harmless: a modifier after a change", "def go\n  self.coupon = nil if note\n  coupon.code if coupon\nend", WITH],
  ["harmless: assigned, then read under a modifier", "def go\n  self.coupon = Coupon.first unless coupon\n  coupon&.code\nend", WITH],

  # Handed on, and the reader is written, but not with nil, or not there
  ["harmless: handed on, given another", hand.("o.coupon = Coupon.first!"), WITH],
  ["harmless: handed on, ||= on the reader", hand.("o.coupon ||= Coupon.first!"), WITH],
  ["harmless: handed on, written where it is nil", hand.("o.coupon = Coupon.first! if o.coupon.nil?"), WITH],
  ["harmless: handed on, a guard before the write", hand.("return if o.coupon\n    o.coupon = nil"), WITH],
  ["harmless: handed on, the write in a kept block", hand.("@later = -> { o.coupon = nil }"), WITH],
  ["harmless: handed on, a copy written", hand.("o.dup.coupon = nil"), WITH],
  ["harmless: handed on, the local written first", hand.("o = o.dup\n    o.coupon = nil"), WITH],
  ["harmless: self given another", "def go\n  if coupon\n    self.coupon = Coupon.first!\n    coupon.code\n  end\nend", WITH],
  ["handed on, cleared through its id by update!", hand.("o.update!(coupon_id: nil)"), WITH],
  ["handed on, its id cleared", hand.("o.coupon_id = nil"), WITH],
  ["handed on, cleared by a method of the app", "def clearN = self.coupon = nil\n#{hand.("o.clearN")}", WITH],
  ["handed on twice, cleared", "class Clear\n  def clearN(x) = x.coupon = nil\nend\n#{hand.("Clear.new.clearN(o)")}", WITH],

  # Handed on, and the value written is nil where its text does not say so.
  # The first of each pair has a test the checker follows, the second one
  # that it does not, where what is not known has to stay a change.
  ["nil by a finder, a plain test", hand.("o.coupon = Coupon.find_by(id: 0)"), WITH],
  ["nil by a finder, a safe call", hand.("o.coupon = Coupon.find_by(id: 0)").sub("if coupon\n", "if coupon&.percent\n"), WITH],
  ["nil by a local, a plain test", hand.("other = nil\n    o.coupon = other"), WITH],
  ["nil by a local, a safe call", hand.("other = nil\n    o.coupon = other").sub("if coupon\n", "if coupon&.percent\n"), WITH],
  ["nil by update!, a plain test", hand.("o.update!(coupon: Coupon.find_by(id: 0))"), WITH],
  ["nil by update!, a safe call", hand.("o.update!(coupon: Coupon.find_by(id: 0))").sub("if coupon\n", "if coupon&.percent\n"), WITH],
  ["nil by a case, a plain test", hand.("o.coupon = case o.status when 'none' then Coupon.first else nil end"), WITH],
  ["nil by a case, a safe call", hand.("o.coupon = case o.status when 'none' then Coupon.first else nil end").sub("if coupon\n", "if coupon&.percent\n"), WITH],
  ["a lambda called at once, a plain test", hand.("-> { o.coupon = nil }.call"), WITH],
  ["a lambda called at once, a safe call", hand.("-> { o.coupon = nil }.call").sub("if coupon\n", "if coupon&.percent\n"), WITH],
  ["a thread joined, a plain test", hand.("Thread.new { o.coupon = nil }.join"), WITH],
  ["a thread joined, a safe call", hand.("Thread.new { o.coupon = nil }.join").sub("if coupon\n", "if coupon&.percent\n"), WITH]
].freeze
