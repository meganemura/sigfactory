# frozen_string_literal: true

# A write of an instance variable in a method that also changes a list. The
# list holds Integers by its text, and gets a value of another class by a
# second name first, so the checker believes a wrong element type. The verdict
# says what a rule may do with the write: "keep" where the element cannot
# decide the value, "hold" where it can, and "either" where it only chooses among
# values that the checker all counts. In the form of bin/probe.
#
# [verdict, what happens, the body after the change, the value put in, other members, other classes]
FORMS = [
  ["keep", "a new object", "@held = Ok.new", '"x"'],
  ["keep", "a new object that takes the list", "@held = Box.new(rows)", '"x"'],
  ["keep", "the count", "@held = rows.size", '"x"'],
  ["keep", "a new object, behind an or", "@held ||= Ok.new", '"x"'],
  ["keep", "a new object, the list by an or in a local", "(x ||= rows) << 2\n    @held = Ok.new", '"x"'],
  ["keep", "a new object on a way that reads an element", "if rows.last then @held = Ok.new end", '"x"'],
  ["hold", "the last", "@held = rows.last", '"x"'],
  ["hold", "the last through a local", "one = rows.last\n    @held = one", '"x"'],
  ["hold", "the last through an or in a local", "(x ||= rows)\n    @held = x.last", '"x"'],
  ["hold", "the last after a loop", "held = 0\n    2.times { |at| held = rows.last if at == 1 }\n    @held = held", '"x"'],
  ["hold", "the last in a while", "at = 0\n    while at < 1\n      @held = rows.last\n      at += 1\n    end", '"x"'],
  ["hold", "the last in a rescue", "begin\n      raise ArgumentError\n    rescue ArgumentError\n      @held = rows.last\n    end", '"x"'],
  ["hold", "each in a block", "rows.each { |one| @held = one }", '"x"'],
  ["hold", "each in a block with no name", "rows.each { @held = _1 }", '"x"'],
  ["hold", "the last by a yield", "each_one { |one| @held = one }", '"x"', "  def each_one = yield(rows.last)"],
  ["hold", "the last by instance_exec on self", "instance_exec(rows.last) { |one| @held = one }", '"x"'],
  ["hold", "instance_variable_set", "@held = 1\n    instance_variable_set(:@held, rows.last)", '"x"'],
  ["hold", "a multiple write", "@held, @other = rows.last, 1", '"x"'],
  ["hold", "a method that gives its argument", "@held = same(rows.last)", '"x"', "  def same(one) = one"],
  ["hold", "a new that gives its argument", "@held = Odd.new(rows.last)", '"x"', "", "class Odd\n  def self.new(one) = one\nend\n"],
  # The element only chooses, and is nowhere in the value.
  ["either", "a choice by the class", "@held = rows.last.is_a?(String) ? \"a\" : 1", '"x"'],
  ["either", "a choice by a local", "text = rows.last.is_a?(String)\n    @held = text ? \"a\" : 1", '"x"'],
  ["either", "a choice by a case", "@held =\n      case rows.last\n      when Integer then 1\n      else \"a\"\n      end", '"x"'],
  ["either", "a choice around the write", "if rows.last.is_a?(Integer)\n      @held = 1\n    else\n      @held = \"a\"\n    end", '"x"'],
  ["either", "a choice by a guard", "@held = 1\n    return if rows.last.is_a?(Integer)\n    @held = \"a\"", '"x"'],
  ["either", "a choice by an answer", "@held = rows.last.respond_to?(:upcase) ? \"a\" : 1", '"x"'],
  ["either", "a choice by an or", "@held = (rows.last || \"a\")", "nil"],
  ["either", "a choice by an and", "@held = (rows.last && 1)", "nil"],
  # Ruby's own method whose overload the element chooses.
  ["hold", "a sum", "@held = 1 + rows.last", "1.5"],
  ["hold", "a sum by an operator", "@held = 1\n    @held += rows.last", "1.5"],
  ["hold", "a number or nil", "@held = Integer(\"z\", exception: rows.last)", "false"],
  ["hold", "a method that takes the element, and asks it", "@held = after(rows.last)", '"x"', "  def after(one) = one.succ"]
].freeze
CLASSES = "require \"json\"\nclass Ok\nend\nclass Box\n  def initialize(all) = @all = all\nend\n"
# Where the list stands: in a variable that the checker reads as untyped once
# another guard holds the variable, or in a local, which it types by the first
# value alone, so that the hold on the write is the only guard.
CASES = %w[ivar local].flat_map do |place|
  FORMS.filter_map do |verdict, name, body, value, more, others|
    next if place == "local" && more.to_s.include?("rows")

    json = { "\"x\"" => "[\\\"x\\\"]", "nil" => "[null]", "1.5" => "[1.5]", "false" => "[false]" }.fetch(value)
    list = place == "local" ? "    rows = [1]\n" : ""
    ["#{place}, #{verdict}: #{name}",
      "#{CLASSES}#{others}class Q\n#{"  def rows = @rows ||= [1]\n" if place == "ivar"}  def held = @held\n  def go\n#{list}    list = [rows].first\n    " \
      "list << JSON.parse(\"#{json}\").first\n    #{body}\n  end\n#{more.to_s.empty? ? "" : "#{more}\n"}end\n",
      "Q.new.tap(&:go).held", "Q#held"]
  end
end.select { |name, *| ENV["ONLY"].nil? || name.include?(ENV["ONLY"]) }.freeze
