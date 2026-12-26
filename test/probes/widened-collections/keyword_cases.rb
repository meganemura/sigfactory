# frozen_string_literal: true

# An element handed on by a keyword is no collection; a list handed on so is one, and may change
# there.
LABEL = <<~RUBY
  class Label
    attr_reader :text
    def initialize(text:, **rest)
      @text = text
      @rest = rest
    end
    def add = @text << "x"
  end
RUBY
item = lambda do |name, body, expression = "Q.new.kept(\"a,b\")", target = "Q#kept"|
  [name, { "src.rb" => LABEL, "probe.rb" => "require_relative \"src\"\nclass Q\n  def kept(line)\n    list = \"\#{line}\".split(\",\")\n#{body.split("; ").map { "    #{_1}\n" }.join}  end\nend\n" }, expression, target]
end

CASES = [
  item.("an element", "Label.new(text: list.first).text"),
  item.("the list, of an element", "Label.new(text: list.first); list.last"),
  item.("the list itself", "l = Label.new(text: list); l.text << 1; list.last"),
  item.("the list itself, changed in the object", "ints = [1]; l = Label.new(text: ints); l.add; ints.last"),
  item.("the list and an element", "ints = [1]; l = Label.new(text: ints.first, more: ints); l.instance_variable_get(:@rest)[:more] << 'x'; ints.last"),
  item.("the list in a list", "ints = [1]; l = Label.new(text: [ints]); l.text.first << 'x'; ints.last"),
  item.("an element that is a list", "ints = [1]; all = [ints]; l = Label.new(text: all.first); l.add; ints.last"),
  item.("an element or the list", "ints = [1]; l = Label.new(text: line ? ints : ints.first); l.add; ints.last"),
  item.("two calls of a name on a line", "ints = [1]; [Label.new(text: ints.first), Label.new(text: ints)].last.add; ints.last"),
  item.("a splat of keywords", "ints = [1]; h = { text: ints }; Label.new(**h).add; ints.last")
].freeze
