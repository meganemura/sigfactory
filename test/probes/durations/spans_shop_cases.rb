# frozen_string_literal: true

require "date"

# A length of time in a block or a call of a class body, and where its value goes (the
# rule of DurationSums). `fill` is the `setup` block of a test, which writes on the object, and `keep` is a
# private class method whose parameter gets its type from the calls. In a Rails app a Date and an hour
# give a TimeWithZone. In the form of bin/probe. A name that starts with "right" is a control. ONLY
# holds the numbers of the forms to lay in one shop.
ZONED = "Instance[%w[ActiveSupport::TimeWithZone DateAndTime::Compatibility Comparable Object ActiveSupport::Tryable Kernel BasicObject]]"
fill = ->(body, read = "@day") { ["setup #{body}\n  def made = #{read}\n  test(\"x\") { made }", "Span#made"] }
keep = ->(call, params: "one", body: "[one].first") { ["class << self\n    def run = keep(Date.today)\n\n    private\n\n    def keep(#{params}) = #{body}\n  end\n  LAST = #{call}\n  def self.last = LAST", "Span.keep"] }
FORMS = {
  "right, a number" => [*fill.("{ @day = 1 }"), "1"],
  "right, a date" => [*fill.("{ @day = Date.today }"), "Date.today"],
  "right, a date in a call" => [*keep.("keep(Date.today)"), "Date.today"],
  "right, a date beside a length" => [*fill.("{ @day = Date.today }").then { |body, target| ["def self.wait(one) = one\n  wait 5.minutes\n  #{body}", target] }, "Date.today"],
  "a sum" => fill.("{ @day = Date.today + 1.hour }"),
  "a sum in a block of lines" => fill.("do\n    @n = 1\n    @day = Date.today + 1.hour\n  end"),
  "a write that a second one reads" => fill.("do\n    @base = Date.today + 1.hour\n    @day = @base\n  end"),
  "added in place" => fill.("do\n    @day = Date.today\n    @day += 1.hour\n  end"),
  "a branch" => fill.("do\n    if @n\n      @day = Date.today\n    else\n      @day = Date.today + 1.hour\n    end\n  end"),
  "a branch as a value" => fill.("do\n    @day = if @n\n      Date.today\n    else\n      Date.today + 1.hour\n    end\n  end"),
  "a branch as a value, the length first" => fill.("do\n    @day =\n      if @n.nil?\n        Date.today + 1.hour\n      else\n        Date.today\n      end\n  end"),
  "a block in the block" => fill.("do\n    @day = [1].map do\n      Date.today + 1.hour\n    end.first\n  end"),
  "a block whose write stands around" => fill.("do\n    @day =\n      tap do\n        @n = 1\n      end.then { Date.today + 1.hour }\n  end"),
  "a chain of lines" => fill.("do\n    @day = [Date.today]\n      .map { _1 + 1.hour }\n      .first\n  end"),
  "brackets" => fill.("do\n    @day = (\n      Date.today +\n        1.hour\n    )\n  end"),
  "a multiple write" => fill.("do\n    @day, @n =\n      Date.today + 1.hour,\n      1\n  end"),
  "a list, read later" => fill.("do\n    @days = [Date.today + 1.hour]\n    @day = @days.first\n  end"),
  "a list, pushed, read later" => fill.("do\n    @days = [Date.today]\n    @days << Date.today + 1.hour\n    @day = @days.last\n  end"),
  "a list in a block, pushed" => fill.("{ @days = [Date.today].push(Date.today + 1.hour) }", "@days.last"),
  "a hash, written" => fill.("do\n    @days = { a: Date.today }\n    @days[:b] = Date.today + 1.hour\n    @day = @days[:b]\n  end"),
  "a length, kept" => fill.("do\n    @gap = 1.hour\n    @day = Date.today + @gap\n  end"),
  "a rescue" => fill.("do\n    @day = Date.today + 1.hour\n  rescue StandardError\n    @day = Date.today\n  end"),
  "a local" => fill.("do\n    day = Date.today + 1.hour\n    @day = day\n  end"),
  "a local of a pattern" => fill.("do\n    Date.today + 1.hour => day\n    @day = day\n  end"),
  "a local outside" => ["day = Date.today\n  setup { @day = day }\n  day += 1.hour\n  def made = @day\n  test(\"x\") { made }", "Span#made"],
  "a call through the object" => ["#{fill.("{ keep_day(Date.today + 1.hour) }")[0]}\n  def keep_day(one) = @day = one\n  private :keep_day", "Span#made"],
  "a writer of the object" => ["attr_accessor :day\n  setup { self.day = Date.today + 1.hour }\n  def made = day\n  test(\"x\") { made }", "Span#made"],
  "a yield" => ["#{fill.("do\n    hold do\n      Date.today + 1.hour\n    end\n  end")[0]}\n  def hold = @day = yield\n  private :hold", "Span#made"],
  "a call" => keep.("keep(Date.today + 1.hour)"),
  "a call on more lines" => keep.("keep(\n    Date.today +\n      1.hour\n  )"),
  "a call with a keyword" => keep.("keep(\n    one:\n      Date.today + 1.hour\n  )", params: "one:").then { |body, target| [body.sub("keep(Date.today)", "keep(one: Date.today)"), target] },
  "a call that gets a call" => keep.("keep(\n    [Date.today + 1.hour]\n      .first\n  )"),
  "a call that gets a block's value" => keep.("keep([1].map { Date.today + 1.hour }.first)"),
  "a call that gets a variable of the class" => keep.("keep(@base)").then { |body, target| [body.sub("LAST =", "@base = Date.today + 1.hour\n  LAST ="), target] },
  "a call that gets a constant" => keep.("keep(BASE)").then { |body, target| [body.sub("LAST =", "BASE = Date.today + 1.hour\n  LAST ="), target] },
  "a call that gets a constant's list" => keep.("keep(BASE.last)").then { |body, target| [body.sub("LAST =", "BASE = [Date.today]\n  BASE << Date.today + 1.hour\n  LAST ="), target] },
  "a call that gets a reader's value" => keep.("keep(day)").then { |body, target| [body.sub("LAST =", "class_attribute :day, default: Date.today + 1.hour\n  LAST ="), target] },
  "a call that gets a class method's value" => keep.("keep(base)").then { |body, target| [body.sub("LAST =", "def self.base = Date.today + 1.hour\n  LAST ="), target] },
  "a call in a list of calls" => keep.("[1].each { keep(Date.today) && keep(Date.today + 1.hour) } && keep(Date.today + 1.hour)")
}.freeze
ROWS = FORMS.each_with_index.map { |(name, (body, target, value)), at| [at, name, body.gsub(/@(days?|base|gap|n)\b/) { "@#{$1}_#{at}" }.gsub(/\bkeep\b/, "keep#{at}"), target.sub("Span", "Span#{at}").sub(".keep", ".keep#{at}"), value || ZONED] }.freeze
KEPT = ENV["ONLY"] ? ROWS.values_at(*ENV["ONLY"].split(",").map(&:to_i)) : ROWS
SHOP = { "config" => "\nSigfactory.infer_types = true\nSigfactory.check_tests = true\n", "write" => KEPT.to_h { |at, _, body| body.include?("setup") ? ["test/models/span#{at}_test.rb", "require \"test_helper\"\nclass Span#{at} < ActiveSupport::TestCase\n  #{body}\nend\n"] : ["app/models/span#{at}.rb", "class Span#{at}\n  #{body}\nend\n"] } }.freeze
CASES = KEPT.map { |_, name, _, target, value| [name, nil, value, target] }.freeze
