# frozen_string_literal: true

require "test_helper"

# The refusals of a nil on a block that each caller gives.
class GivenBlocksTest < Minitest::Test
  OWN = "class Shelf\n  def self.walk(order, &block)\n    block.call(order)\n    order.each { |one| walk(one, &block) }\n  end\nend\n"

  def given?(callers, own: OWN, method: "call", path: "script/run.rb")
    at = own.lines.index { _1.include?("block.") } or raise "no call"
    row = Sigfactory::Diagnostic.new(path: "lib/shelf.rb", line: at + 1, column: own.lines[at].index("block.") + 6, severity: "error", id: "Ruby::NoMethod", message: "Type `(^ -> untyped | nil)` does not have method `#{method}`",
                                     model: nil, kind: nil, name: nil, nil_read: nil, suggestion: nil)
    texts = { "lib/shelf.rb" => own, path => callers }
    Sigfactory::GivenBlocks.new(-> { texts }) { texts.fetch(_1) }.given?(row)
  end

  def test_a_block_that_each_caller_gives
    ["Shelf.walk(1) { |order| p order }\n", "Shelf.walk(1, &:save)\nShelf.walk(2) do\nend\n", "Shelf.walk(1, &method(:p))\n", "Shelf.walk(1, &->(a) { a })\n",
     "def all(&given) = Shelf.walk(1, &given)\nall { 1 }\n", "def walk(order, &block) = Shelf.walk(order, &block)\nwalk(1) { 2 }\n", "# walk and :walker\nShelf.walk(1) { 1 }\n"].each { assert given?(_1), _1 }
  end

  def test_a_caller_that_may_give_none
    ["", "Shelf.walk(1)\n", "Shelf.walk(1) { 1 }\nShelf.walk(2)\n", "Shelf.walk(1, &nil)\n", "Shelf.walk(1, &given)\n", "Shelf.walk(1) { 1 }\nShelf.send(:walk, 2)\n", "Shelf.walk(1) { 1 }\nShelf.send(\"walk\", 2)\n",
     "def all(&given) = Shelf.walk(1, &given)\n", "def all(&given) = Shelf.walk(1, &given)\nall\n", "def all(&given)\n  given = nil if rand > 1\n  Shelf.walk(1, &given)\nend\nall { 1 }\n",
     "def all(&) = Shelf.walk(1, &)\nall { 1 }\n"].each { refute given?(_1), _1 }
    refute given?("<% Shelf.walk(1) { 1 } %>", path: "app/views/a.html.erb")
    refute given?("Shelf.walk(1) { 1 }\n", method: "clal")
  end

  def test_the_name_is_the_block_of_the_method
    use = "Shelf.walk(1) { 1 }\n"
    assert given?(use, own: "def walk(&block) = [1].each { block.call(_1) }\n")
    ["def walk(block) = block.call(1)\n", "def walk(&block)\n  block = nil if rand > 1\n  block.call(1)\nend\n", "def walk(&block) = [nil].each { |block| block.call(1) }\n", "def walk(&block) = [nil].each { |a; block| block.call(1) }\n",
     "block = nil\nblock.call\n", "def walk(&other)\n  block = other\n  block.call\nend\n"].each { refute given?(use, own: _1), _1 }
  end

  def test_the_check_asks_the_callers
    Dir.mktmpdir do |dir|
      root = File.realpath(dir)
      { "labels.gemspec" => "Gem::Specification.new { |s| s.name = %(labels) }", "Steepfile" => "target :lib do\n  signature \"sig\"\n  check \"lib\"\nend\n",
        "lib/labels.rb" => "class Labels\n  def all(&block) = block.call(1)\n  def open(&block) = block.call(1)\n  def paid(&block) = block.clal(1)\n  def owed(&block) = block.arity\nend\n",
        "lib/use.rb" => "class Use\n  def go = Labels.new.all { 1 }\n  def on = Labels.new.open\n  def off = Labels.new.paid { 1 }\n  def in = Labels.new.owed { 1 }\nend\n" }.each { |path, text| Probe.write(root, path, text) }
      status, out, err = Shop.sigfactory(root, "rbs")
      assert_equal 0, status, out + err
      _, out, = Shop.sigfactory(root, "check", "--no-baseline")
      assert_equal %w[3 4], out.scan(%r{^lib/labels\.rb:(\d+):\d+: \[error\]}).flatten, out
    end
  end
end
