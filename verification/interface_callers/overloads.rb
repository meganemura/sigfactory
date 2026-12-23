# Calls of methods whose parameter gets its interface by overloads: one for
# the body alone, where the body asks for more on some ways, and one for each
# truth of a flag. The methods of a case have a name of their own (NAME),
# since a call that fits no overload takes away what all methods of that name
# have, and one case would hide another.
flags = {
  "FlagLeftOut" => ["def self.NAME(row, detail = false)\n  return 1 unless detail\n  row.total.to_s\nend", "NAME(5)"],
  "FlagFalse" => ["def self.NAME(row, detail = false)\n  return 1 unless detail\n  row.total.to_s\nend", "NAME(5, false)"],
  "FlagNil" => ["def self.NAME(row, detail = false)\n  return 1 unless detail\n  row.total.to_s\nend", "NAME(5, nil)"],
  "FlagVariable" => ["def self.NAME(row, detail = false)\n  return 1 unless detail\n  row.total.to_s\nend", "detail = Order.none.exists?\n  NAME(5, detail)"],
  "FlagVariableLiteral" => ["def self.NAME(row, detail = false)\n  return 1 unless detail\n  row.total.to_s\nend", "detail = false\n  NAME(5, detail)"],
  "FlagExpression" => ["def self.NAME(row, detail = false)\n  return 1 unless detail\n  row.total.to_s\nend", "NAME(5, 1 > 2)"],
  "FlagNegated" => ["def self.NAME(row, detail = false)\n  return 1 unless detail\n  row.total.to_s\nend", "NAME(5, !true)"],
  "FlagConstant" => ["DETAIL = false\ndef self.NAME(row, detail = false)\n  return 1 unless detail\n  row.total.to_s\nend", "NAME(5, DETAIL)"],
  "FlagTernary" => ["def self.NAME(row, detail = false)\n  return 1 unless detail\n  row.total.to_s\nend", "NAME(5, Order.none.any? ? true : false)"],
  "FlagString" => ["def self.NAME(row, mode = nil)\n  return 1 unless mode\n  row.total.to_s\nend", "NAME(Order.first!, \"full\")"],
  "FlagZero" => ["def self.NAME(row, limit = nil)\n  return 1 unless limit\n  row.total.to_s\nend", "NAME(Order.first!, 0)"],
  "FlagOther" => ["def self.NAME(row, limit = nil)\n  return row.to_s unless limit\n  row.first(limit).to_s\nend", "NAME([1], 1) + NAME(5)"],
  "FlagBothWays" => ["def self.NAME(row, full = false)\n  full ? row.total.to_s : row.upcase\nend", "NAME(\"a\") + NAME(Order.first!, true)"],
  "FlagBothWaysVariable" => ["def self.NAME(row, full = false)\n  full ? row.total.to_s : row.upcase\nend", "[[\"a\", false], [Order.first!, true]].each { |row, full| NAME(row, full) }"],
  "FlagBothWaysBool" => ["def self.NAME(row, full = false)\n  full ? row.total.to_s : row.upcase\nend", "full = Order.none.exists?\n  row = full ? Order.first! : \"a\"\n  NAME(row, full)"],
  "FlagBothWaysOneType" => ["def self.NAME(row, full = false)\n  full ? row.total.to_s : row.upcase\nend", "full = Order.none.exists?\n  NAME(\"a\", full)"],
  "FlagKeyword" => ["def self.NAME(row, detail: false)\n  return 1 unless detail\n  row.total.to_s\nend", "NAME(5)\n  NAME(5, detail: false)\n  NAME(Order.first!, detail: true)"],
  "FlagKeywordVariable" => ["def self.NAME(row, detail: false)\n  return 1 unless detail\n  row.total.to_s\nend", "detail = Order.none.exists?\n  NAME(5, detail:)"],
  "FlagKeywordSplat" => ["def self.NAME(row, detail: false)\n  return 1 unless detail\n  row.total.to_s\nend", "options = { detail: false }\n  NAME(5, **options)"],
  "FlagKeywordSplatLiteral" => ["def self.NAME(row, detail: false)\n  return 1 unless detail\n  row.total.to_s\nend", "NAME(5, **{ detail: false })"],
  "FlagKeywordNone" => ["def self.NAME(row, detail: false)\n  return 1 unless detail\n  row.total.to_s\nend", "NAME(5, **{})"],
  "FlagArgumentSplat" => ["def self.NAME(row, detail = false)\n  return 1 unless detail\n  row.total.to_s\nend", "given = [5, false]\n  NAME(*given)"],
  "FlagArgumentSplatTail" => ["def self.NAME(row, detail = false)\n  return 1 unless detail\n  row.total.to_s\nend", "rest = [false]\n  NAME(5, *rest)"],
  "FlagKeywordRequired" => ["def self.NAME(row, detail:)\n  return 1 unless detail\n  row.total.to_s\nend", "NAME(5, detail: false)\n  NAME(5, detail: nil)"],
  "FlagDefaultTrue" => ["def self.NAME(row, plain = true)\n  return 1 if plain\n  row.total.to_s\nend", "NAME(5)\n  NAME(5, true)\n  NAME(5, 1)\n  NAME(5, \"a\")"],
  "FlagDefaultSymbol" => ["def self.NAME(row, plain: :yes)\n  return 1 if plain\n  row.total.to_s\nend", "NAME(5)\n  NAME(5, plain: :no)"],
  "FlagDefaultCall" => ["def self.NAME(row, plain = row.is_a?(Integer))\n  return 1 if plain\n  row.total.to_s\nend", "NAME(5)"],
  "FlagDefaultOther" => ["def self.NAME(row, plain = !row.respond_to?(:total))\n  return 1 if plain\n  row.total.to_s\nend", "NAME(5)\n  NAME(Order.first!)"],
  "FlagBefore" => ["def self.NAME(detail, row)\n  return 1 unless detail\n  row.total.to_s\nend", "NAME(false, 5)\n  NAME(nil, 5)"],
  "FlagBeforeVariable" => ["def self.NAME(detail, row)\n  return 1 unless detail\n  row.total.to_s\nend", "NAME(Order.none.first, 5)"],
  "FlagRecord" => ["def self.NAME(owner, row)\n  return 1 unless owner\n  row.total.to_s\nend", "NAME(Customer.none.first, 5)\n  NAME(Customer.first, Order.first!)"],
  "FlagTwo" => ["def self.NAME(row, a = false, b = false)\n  return 1 unless a && b\n  row.total.to_s\nend", "NAME(5)\n  NAME(5, true)\n  NAME(5, false, true)\n  NAME(Order.first!, true, true)"],
  "FlagSecond" => ["def self.NAME(row, a = 1, b = false)\n  return a unless b\n  row.total.to_s\nend", "NAME(5)\n  NAME(5, 2)\n  NAME(5, 2, false)"],
  "FlagEqual" => ["def self.NAME(row, detail = false)\n  return 1 unless detail == true\n  row.total.to_s\nend", "NAME(5, 7)\n  NAME(5, \"a\")\n  NAME(5)"],
  "FlagNilAsk" => ["def self.NAME(row, limit = nil)\n  return 1 if limit.nil?\n  row.total.to_s\nend", "NAME(5)\n  NAME(5, nil)\n  NAME(Order.first!, false)"],
  "FlagPresent" => ["def self.NAME(row, mode = nil)\n  return 1 if mode.blank?\n  row.total.to_s\nend", "NAME(5, \"\")\n  NAME(5)\n  NAME(5, [])"],
  "FlagCase" => ["def self.NAME(row, mode = nil)\n  case mode\n  when true then row.total.to_s\n  when nil then 1\n  else 2\n  end\nend", "NAME(5, false)\n  NAME(5)\n  NAME(5, :a)"],
  "FlagHandedOn" => ["def self.NAME_in(row, detail) = detail ? row.total.to_s : 1\ndef self.NAME(row, detail = false) = NAME_in(row, detail)", "NAME(5)\n  NAME(5, false)\n  NAME_in(5, nil)"],
  "FlagNegatedOn" => ["def self.NAME_in(row, plain) = plain ? 1 : row.total.to_s\ndef self.NAME(row, detail = false) = NAME_in(row, !detail)", "NAME(5)\n  NAME(5, false)\n  NAME_in(5, true)"],
  "FlagWritten" => ["def self.NAME(row, detail = false)\n  detail = false if row.is_a?(Integer)\n  return 1 unless detail\n  row.total.to_s\nend", "NAME(5, true)"],
  "FlagWrittenInBlock" => ["def self.NAME(row, detail = false)\n  [1].each { detail = false }\n  return 1 unless detail\n  row.total.to_s\nend", "NAME(5, true)"],
  "FlagShadowed" => ["def self.NAME(row, detail = false)\n  return 1 if [false].all? { |detail| !detail }\n  row.total.to_s\nend", "NAME(5, true)"],
  "FlagInstance" => ["def NAME(row, detail = false)\n  return 1 unless detail\n  row.total.to_s\nend", "new.NAME(5)\n  new.NAME(5, false)\n  new.public_send(:NAME, 5, false)\n  new.method(:NAME).call(5, false)"],
  "FlagNew" => ["class Row\n  def initialize(row, detail = false)\n    @total = row.total.to_s if detail\n  end\nend", "Row.new(5)\n  Row.new(5, false)\n  Row.new(Order.first!, true)"],
  "FlagNewVariable" => ["class Line\n  def initialize(row, detail:)\n    @total = detail ? row.total.to_s : 1\n  end\nend", "detail = Order.none.exists?\n  Line.new(5, detail:)"],
  "FlagSuper" => ["class Base\n  def NAME(row, detail = false) = detail ? row.total.to_s : 1\nend\nclass Leaf < Base\n  def NAME(row, detail = false) = super\nend", "Leaf.new.NAME(5)\n  Leaf.new.NAME(5, false)"],
  "FlagRest" => ["def self.NAME(row, detail = false, *more)\n  return more unless detail\n  row.total.to_s\nend", "NAME(5, false, 1)\n  NAME(5, nil, 1, 2)"],
  "FlagOptions" => ["def self.NAME(row, detail: false, **more)\n  return more unless detail\n  row.total.to_s\nend", "NAME(5, size: 1)\n  NAME(5, detail: false, size: 1)"],
}
bodies = {
  "BodyMore" => ["def self.NAME(row)\n  return row.total.to_s unless row.is_a?(Order)\n  row.total.to_s + row.status\nend", "NAME(Order.first!)\n  NAME(Struct.new(:total).new(1))"],
  "BodyBlockIgnored" => ["def self.NAME(row)\n  return row.total.to_s if row.total\n  row.status\nend", "NAME(Order.first!) { 1 }"],
  "BodyBlockPassed" => ["def self.NAME(row)\n  return row.total.to_s if row.total\n  row.status\nend", "work = proc { 1 }\n  NAME(Order.first!, &work)\n  NAME(Order.first!, &nil)\n  NAME(Order.first!, &:to_s)"],
  "BodyYield" => ["def self.NAME(row)\n  return yield(row.total).to_s if row.total\n  row.status\nend", "NAME(Order.first!) { |total| total + 1 }\n  NAME(Order.first!, &:to_s)\n  [Order.first!].map { |row| NAME(row, &:to_s).size }"],
  "BodyYieldNext" => ["def self.NAME(row)\n  got = yield(row.total)\n  got = row.status if got.nil?\n  got.to_s.upcase\nend", "NAME(Order.first!) { next }\n  NAME(Order.first!) { |total| next total if total\n  1 }"],
  "BodyYieldRaise" => ["def self.NAME(row)\n  row.total\n  yield\nrescue ArgumentError\n  row.status\nend", "NAME(Order.first!) { raise ArgumentError }"],
  "BodyBlockLocal" => ["def self.NAME(row, &work)\n  return work.call(row.total).to_s if row.total\n  row.status\nend", "NAME(Order.first!) { |total| total + 1 }"],
  "BodyMethodObject" => ["def self.NAME(row)\n  return row.total.to_s if row.total\n  row.status\nend", "[Order.first!].map(&method(:NAME)).first.size\n  method(:NAME).to_proc.call(Order.first!)\n  method(:NAME).unbind"],
  "BodyMethodObjectFlag" => ["def self.NAME(row, detail = false)\n  return 1 unless detail\n  row.total.to_s\nend", "[5].map(&method(:NAME)).first.to_s\n  [[5, false]].each { |row, detail| method(:NAME).call(row, detail) }"],
  "BodyInterface" => ["class Shown\n  def NAME(row)\n    return row.total.to_s if row.total\n    row.status\n  end\nend\ndef self.NAME_by(shown, row) = shown.NAME(row).size", "NAME_by(Shown.new, Order.first!)"],
  "BodyInterfaceFlag" => ["class Told\n  def NAME(row, detail = false) = detail ? row.total.to_s : \"a\"\nend\ndef self.NAME_by(told) = told.NAME(5).size + told.NAME(Order.first!, true).size", "NAME_by(Told.new)"],
  "BodyCompare" => ["class Money\n  include Comparable\n  attr_reader :cents\n  def initialize(cents) = @cents = cents\n  def <=>(other)\n    return cents <=> other.cents if other.cents\n    other.zero? ? 0 : 1\n  end\nend", "[Money.new(2), Money.new(1)].min.cents\n  [Money.new(2), Money.new(1)].sort.first\n  Money.new(1).clamp(Money.new(0), Money.new(3))"],
  "BodyPlus" => ["class Sum\n  attr_reader :cents\n  def initialize(cents) = @cents = cents\n  def +(other)\n    return self unless other.cents\n    Sum.new(cents + other.cents + other.hash - other.hash)\n  end\nend", "[Sum.new(2), Sum.new(1)].sum(Sum.new(0)).cents\n  [Sum.new(2), Sum.new(1)].inject(:+)\n  [Sum.new(2), Sum.new(1)].reduce { |a, b| a + b }"],
  "BodyEach" => ["class Rows\n  include Enumerable\n  def initialize(rows) = @rows = rows\n  def each(&) = @rows.each(&)\n  def NAME(row)\n    return row.total.to_s if row.total\n    row.status\n  end\nend", "Rows.new([Order.first!]).map { Rows.new([]).NAME(_1) }.first.size"],
  "BodyAlias" => ["class Named\n  def NAME(row)\n    return row.total.to_s if row.total\n    row.status\n  end\n  alias NAME_too NAME\n  alias_method :NAME_three, :NAME\nend", "Named.new.NAME_too(Order.first!)\n  Named.new.NAME_three(Order.first!)"],
  "BodyDelegate" => ["class Held\n  def NAME(row)\n    return row.total.to_s if row.total\n    row.status\n  end\nend\nclass Holder\n  delegate :NAME, to: :held\n  def held = Held.new\nend", "Holder.new.NAME(Order.first!)"],
  "BodyOverride" => ["class Top\n  def NAME(row) = row.total.to_s\nend\nclass Low < Top\n  def NAME(row)\n    return super if row.total\n    row.status\n  end\nend", "Low.new.NAME(Order.first!)\n  [Top.new, Low.new].map { _1.NAME(Order.first!).size }"],
  "BodyRetyped" => ["def self.NAME(row)\n  kept = row\n  return kept.total.to_s if row.total\n  row.status\nend", "NAME(Order.first!).size"],
  "BodyResult" => ["def self.NAME(row)\n  return row if row.total\n  row.status\n  row\nend", "NAME(Order.first!).total\n  NAME(Order.first!).status.size"],
  "BodySafe" => ["def self.NAME(row)\n  return row.total.to_s if row.total\n  row.status\nend", "Order.first&.then { NAME(_1) }\n  order = Order.find_by(id: Order.first!.id)\n  NAME(order) if order"],
  "BodyWrongCount" => ["def self.NAME(row, more = nil)\n  return row.total.to_s if row.total\n  more.size + row.status.size\nend", "NAME(Order.first!, \"a\")\n  NAME(Order.first!)"],
  "BodyFlagBlock" => ["def self.NAME(row, detail = false)\n  return 1 unless detail\n  yield row.total\nend", "NAME(5)\n  NAME(5) { 1 }\n  NAME(5, false) { raise }\n  NAME(Order.first!, true) { |total| total.to_s }"],
}
wrong = {
  "WrongFlagTrue" => ["def self.NAME(row, detail = false)\n  return 1 unless detail\n  row.total.to_s\nend", "NAME(5, true)"],
  "WrongFlagKeyword" => ["def self.NAME(row, detail: false)\n  return 1 unless detail\n  row.total.to_s\nend", "NAME(5, detail: true)"],
  "WrongFlagDefault" => ["def self.NAME(row, full = true)\n  return 1 unless full\n  row.total.to_s\nend", "NAME(5)"],
  "WrongFlagBoth" => ["def self.NAME(row, full = false)\n  full ? row.total.to_s : row.upcase\nend", "NAME(5)"],
  "WrongBody" => ["def self.NAME(row)\n  return row.total.to_s if row.total\n  row.status\nend", "NAME(5)"],
  "WrongBodyNew" => ["class Box\n  def initialize(row)\n    @a = row.total\n    @b = row.status if @a\n  end\nend", "Box.new(5)"],
  "WrongBodyNil" => ["def self.NAME(row)\n  return row.total.to_s if row.total\n  row.status\nend", "NAME(nil)"],
  "WrongBodyBlock" => ["def self.NAME(row)\n  return row.total.to_s if row.total\n  row.status\nend", "NAME(5) { 1 }"],
  "WrongBodyYield" => ["def self.NAME(row)\n  return yield(row.total) if row.total\n  row.status\nend", "NAME(5) { 1 }"],
  "WrongBodyRow" => ["def self.NAME(row)\n  return row.total.to_s if row.total\n  row.status\nend", "NAME(Customer.first!)"],
}
# 5 stands for a value that has none of the methods: a record of another
# class, and nil, since a method that no signature shows may be there on a
# value of any other class, and then the call keeps the parameter untyped.
{ flag: flags, flag_nil: flags, body: bodies, overload_wrong: wrong }.each do |family, cases|
  bare, kind = family == :flag_nil ? %w[nil NilClass] : %w[Customer.first! Customer]
  cases.each do |name, texts|
    name = name.sub("Flag", "NilFlag") if family == :flag_nil
    own = name.gsub(/(?<=[a-z])(?=[A-Z])/, "_").downcase
    methods, calls = texts.map { |text| text.gsub("NAME", own).gsub("Integer", kind).gsub(/(?<=[(\[])5(?=[,)\]])/, bare) }
    CASES[name] = [family, "#{methods}\ndef self.go\n  #{calls}\nend\n"]
  end
end
# The flag is true and the value has none of the methods, and the body never
# asks for one: what the rule takes for a call that surely raises must see it.
sure = {
  "Earlier" => "return 1 if row.is_a?(Integer)\n  return 1 unless detail\n  row.total.to_s",
  "EarlierClass" => "return 1 if Integer === row\n  detail ? row.total.to_s : 1",
  "Between" => "return 1 unless detail\n  return 2 unless row.respond_to?(:total)\n  row.total.to_s",
  "Condition" => "detail && row.respond_to?(:total) ? row.total.to_s : 1",
  "Rescued" => "return 1 unless detail\n  begin\n    row.total.to_s\n  rescue NoMethodError\n    2\n  end",
  "RescuedDef" => "return 1 unless detail\n  row.total.to_s\nrescue StandardError\n  2",
  "RescuedLine" => "return 1 unless detail\n  row.total.to_s rescue 2",
  "Ensured" => "return 1 unless detail\n  row.total.to_s\nensure\n  return 3",
  "Safe" => "return 1 unless detail\n  row.try(:total).to_s",
  "RowWritten" => "row = Order.first! if detail\n  detail ? row.total.to_s : 1",
  "RowWrittenOr" => "row = nil if detail && !row.respond_to?(:total)\n  row ||= Order.first!\n  detail ? row.total.to_s : 1",
  "Swapped" => "detail, row = row.respond_to?(:total), row\n  detail ? row.total.to_s : 1",
  "FlagAnd" => "detail &&= row.respond_to?(:total)\n  detail ? row.total.to_s : 1",
  "FlagAndOperator" => "detail &= false\n  detail ? row.total.to_s : 1",
  "FlagFor" => "for detail in [false] do end\n  detail ? row.total.to_s : 1",
  "FlagRescue" => "begin\n    Integer(\"x\")\n  rescue ArgumentError => detail\n    detail = nil\n  end\n  detail ? row.total.to_s : 1",
  "FlagCapture" => "/(?<detail>b)?/ =~ \"a\"\n  detail ? row.total.to_s : 1",
  "FlagPattern" => "{ detail: false } => { detail: }\n  detail ? row.total.to_s : 1",
  "FlagPatternIn" => "case [false]\n  in [detail] then 1\n  end\n  detail ? row.total.to_s : 1",
  "FlagBinding" => "binding.local_variable_set(:detail, false)\n  detail ? row.total.to_s : 1",
  "FlagLambda" => "turn = -> { detail = false }\n  turn.call\n  detail ? row.total.to_s : 1",
  "FlagInCondition" => "(detail = false) || true\n  detail ? row.total.to_s : 1",
  "FlagLoop" => "3.times { |i| detail = i.zero? }\n  detail ? row.total.to_s : 1",
  "FlagShadowBlock" => "[false].map { |detail| detail ? row.total.to_s : 1 }",
  "FlagShadowLambda" => "->(detail) { detail ? row.total.to_s : 1 }.call(nil)",
  "FlagShadowLocal" => "[1].map { |_; detail| detail ? row.total.to_s : 1 }",
  "Later" => "work = -> { row.total.to_s }\n  detail ? work : 1",
  "LaterBlock" => "return 1 unless detail\n  [].each { row.total.to_s }",
  "LaterBlockSome" => "return 1 unless detail\n  Order.none.each { row.total.to_s }\n  2",
  "LoopNever" => "while detail\n    detail = false\n    break if row.is_a?(Integer)\n    row.total.to_s\n  end",
  "LoopOnce" => "until detail\n    row.total.to_s\n    detail = true\n  end",
  "CaseWhen" => "case\n  when row.is_a?(Integer) then 1\n  when detail then row.total.to_s\n  end",
  "CaseFlag" => "case detail\n  when String then row.total.to_s\n  else 1\n  end",
  "CaseIn" => "case [row, detail]\n  in [Order, true] then row.total.to_s\n  else 1\n  end",
  "Defined" => "return 1 unless detail\n  defined?(row.total) ? 1 : 2",
  "Raised" => "raise ArgumentError if detail && row.is_a?(Integer)\n  detail ? row.total.to_s : 1",
  "Thrown" => "catch(:done) do\n    throw :done if row.is_a?(Integer)\n    detail ? row.total.to_s : 1\n  end",
  "ThrownDeep" => "stop = -> { throw :done if row.is_a?(Integer) }\n  catch(:done) do\n    stop.call\n    detail ? row.total.to_s : 1\n  end",
  "Argument" => "return 1 unless detail\n  row.is_a?(Integer) || row.total.to_s",
  "ArgumentReturn" => "return 1 unless detail\n  [(return 2 if row.is_a?(Integer)), row.total.to_s]",
  "Interrupted" => "return 1 unless detail\n  [1].each { return 2 if row.is_a?(Integer) }\n  row.total.to_s",
  "InterruptedCall" => "return 1 unless detail\n  yield row if block_given?\n  row.total.to_s",
  "Given" => "return 1 unless detail\n  row.define_singleton_method(:total) { 1 } if row.is_a?(Customer)\n  row.is_a?(Integer) ? 1 : row.total.to_s",
  "Unless" => "unless detail && !row.is_a?(Integer)\n    return 1\n  end\n  row.total.to_s",
  "Not" => "return 1 if !detail || row.is_a?(Integer)\n  row.total.to_s",
  "OrNot" => "(row.is_a?(Integer) or !detail) ? 1 : row.total.to_s",
  "Xor" => "detail ^ true ? row.total.to_s : 1",
  "Equal" => "detail == :full ? row.total.to_s : 1",
  "Nested" => "if detail\n    if row.is_a?(Integer) then 1 else row.total.to_s end\n  end",
  "Redo" => "again = false\n  begin\n    raise \"a\" unless again\n    detail ? row.total.to_s : 1\n  rescue RuntimeError\n    again = true\n    detail = false\n    retry\n  end",
}
{ flag_sure: ["row, detail = false", "NAME(5, true)\n  NAME(Order.first!, true)\n  NAME(5, false)"],
  flag_sure_word: ["row, detail: false", "NAME(5, detail: true)\n  NAME(Order.first!, detail: true)\n  NAME(5)"],
  flag_sure_nil: ["row, detail = nil", "NAME(5, 1)\n  NAME(Order.first!, \"a\")\n  NAME(5)"] }.each do |family, (parameters, calls)|
  sure.each do |name, body|
    given = calls
    given = "NAME(5, true) { return }" if name == "InterruptedCall" && family != :flag_sure_word
    given = "NAME(5, detail: true) { return }" if name == "InterruptedCall" && family == :flag_sure_word
    given = given.lines.map { |line| "(#{line.chomp} rescue 1)" }.join("\n  ") if name == "Raised"
    all = "Sure#{{ flag_sure: "", flag_sure_word: "Word", flag_sure_nil: "Nil" }.fetch(family)}#{name}"
    own = all.gsub(/(?<=[a-z])(?=[A-Z])/, "_").downcase
    bare, kind = family == :flag_sure_nil ? %w[nil NilClass] : %w[Customer.first! Customer]
    methods, called = ["def self.NAME(#{parameters})\n  #{body}\nend", given].map { |text| text.gsub("NAME", own).gsub(/\bInteger\b(?!\()/, kind).gsub(/(?<=[(\[])5(?=[,)\]])/, bare) }
    CASES[all] = [family, "#{methods}\ndef self.go\n  #{called}\nend\n"]
  end
end
# Methods that need a block, on values that have them.
{ "Transaction" => ["def self.NAME(row) = row.transaction { row.save! }", "NAME(Order.first!)"],
  "TransactionMistake" => ["def self.NAME(row) = row.transaction { row.save! }", "NAME(nil)"],
  "Mutex" => ["def self.NAME(lock) = lock.synchronize { 1 }", "NAME(Mutex.new)\n  NAME(Monitor.new)"],
  "FetchValues" => ["def self.NAME(rows) = rows.to_h { |row| [row, 1] }", "NAME([1])\n  NAME({ a: 1 })"],
  "Partition" => ["def self.NAME(rows) = rows.each_with_object([]) { |row, all| all << row }.size", "NAME([1])\n  NAME({ a: 1 })\n  NAME(1..2)\n  NAME(Order.all)"],
  "Sorted" => ["def self.NAME(rows) = rows.sort_by { |row| row.to_s }.size", "NAME([1])\n  NAME(Order.all)\n  NAME(Order.all.to_a)"],
  "Silence" => ["def self.NAME(log) = log.silence { 1 }", "NAME(Rails.logger)"],
  "InBatches" => ["def self.NAME(rows) = rows.find_each { |row| row.id }", "NAME(Order)\n  NAME(Order.all)\n  NAME(Order.first!.customer.orders)"],
  "OwnYield" => ["class Rows\n  def each_row = yield(1)\nend\ndef self.NAME(rows) = rows.each_row { _1 }", "NAME(Rows.new)"],
  "OwnBlock" => ["class Table\n  def each_line(&work) = [1].each(&work)\nend\ndef self.NAME(rows) = rows.each_line { _1 }", "NAME(Table.new)"],
}.each do |name, texts|
  own = "needs_block#{name.gsub(/[A-Z]/) { "_#{_1.downcase}" }}"
  methods, calls = texts.map { |text| text.gsub("NAME", own) }
  CASES["NeedsBlock#{name}"] = [:needs_block, "#{methods}\ndef self.go\n  #{calls}\nend\n"]
end
