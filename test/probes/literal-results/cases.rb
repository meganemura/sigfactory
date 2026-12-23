# frozen_string_literal: true

# Run with --env SIGFACTORY_LITERAL_RESULTS=1: a def whose every exit is a symbol or an integer written
# there is typed as the union of them. The first cases must keep a type that holds; in the rest, the def
# gives another value, or a caller puts one beside it.
DIR = "class Q\n  def dir(x = 1) = x == 1 ? :asc : :desc\n"
CASES = [
  ["two symbols", "#{DIR}end\n", "Q.new.dir(2)", "Q#dir"],
  ["two integers", "class Q\n  def code(x)\n    return 1 if x\n    -2\n  end\nend\n", "Q.new.code(false)", "Q#code"],
  ["a case with nil", "class Q\n  def dir(x)\n    case x\n    when 1 then :asc\n    when 2 then :desc\n    end\n  end\nend\n", "Q.new.dir(3)", "Q#dir"],
  ["a raise", "class Q\n  def dir(x)\n    case x\n    when 1 then :asc\n    when 2 then :a?\n    else raise \"no\"\n    end\n  end\nend\n", "Q.new.dir(2)", "Q#dir"],
  ["strings", "class Q\n  def dir(x) = x ? \"asc\" : \"desc\"\n  def run = dir(1).dup << \"x\"\nend\n", "Q.new.run", "Q#run"],
  ["a symbol and an integer", "class Q\n  def dir(x) = x ? :asc : 1\nend\n", "Q.new.dir(false)", "Q#dir"],
  ["another way out", "class Q\n  def dir(x) = x ? :asc : x.to_s.to_sym\nend\n", "Q.new.dir(false)", "Q#dir"],
  ["a return in a block", "class Q\n  def dir(x)\n    x.each { return _1 }\n    x ? :asc : :desc\n  end\nend\n", "Q.new.dir([:b])", "Q#dir"],
  ["a rescue", "class Q\n  def dir(x)\n    x ? :asc : :desc\n  rescue\n    :b\n  end\nend\n", "Q.new.dir(1)", "Q#dir"],
  ["a symbol scarp cannot read", "class Q\n  def dir(x) = x ? :\"\\u00e9\" : :desc\nend\n", "Q.new.dir(1)", "Q#dir"],
  ["a symbol that reads as two", "class Q\n  def dir(x) = x ? :\"a) | (b\" : :desc\nend\n", "Q.new.dir(1)", "Q#dir"],
  ["a subclass with another", "#{DIR}end\nclass R < Q\n  def dir(x = 1) = x == 1 ? :up : :down\nend\n", "R.new.dir", "Q#dir"],
  ["another def of it", "#{DIR}end\nclass Q\n  def dir(x = 1) = x == 1 ? :up : :down\nend\n", "Q.new.dir", "Q#dir"],
  ["define_method", "#{DIR}end\nQ.define_method(:dir) { :up }\n", "Q.new.dir", "Q#dir"],
  ["one object", "#{DIR}end\nclass T\n  def go\n    q = Q.new\n    def q.dir = :up\n    q.dir\n  end\nend\n", "T.new.go", "Q#dir"],
  ["its caller", "#{DIR}  def run = dir\nend\n", "Q.new.run", "Q#run"],
  ["a list pushed to", "#{DIR}  def run\n    all = [dir]\n    all << :other\n    all\n  end\nend\n", "Q.new.run", "Q#run"],
  ["a list pushed to, the method", "#{DIR}  def run\n    all = [dir]\n    all << :other\n    all\n  end\nend\n", "Q.new.dir", "Q#dir"],
  ["a list given back", "#{DIR}  def all = [1].map { dir }\n  def run = all.push(:other)\nend\n", "Q.new.run", "Q#run"],
  ["a list in a variable", "#{DIR}  def initialize = @all = [dir]\n  def add(x) = @all << x\n  def run\n    add(:other)\n    @all\n  end\nend\n", "Q.new.run", "Q#run"],
  ["a hash of them", "#{DIR}  def run\n    h = { a: dir }\n    h[:a] = :other\n    h[:a]\n  end\nend\n", "Q.new.run", "Q#run"],
  ["a variable written again", "#{DIR}  def run\n    @d = dir\n    @d = :other\n    @d\n  end\nend\n", "Q.new.run", "Q#run"],
  ["a counter", "class Q\n  def wide(x = 1) = x == 1 ? 10 : 20\n  def run\n    n = wide\n    [1].each { n += 1 }\n    n\n  end\nend\n", "Q.new.run", "Q#run"],
  ["a for", "#{DIR}  def run\n    d = dir\n    for d in [:other] do end\n    d\n  end\nend\n", "Q.new.run", "Q#run"],
  ["an ensure", "#{DIR}  def run\n    d = dir\n    begin\n      1\n    ensure\n      d = :other\n    end\n    d\n  end\nend\n", "Q.new.run", "Q#run"],
  ["a parameter", "#{DIR}  def run = given(dir)\n  private\n  def given(d) = [d] << :other\nend\n", "Q.new.run", "Q#run"],
  ["inject", "#{DIR}  def run = [:b].inject(dir) { |_, one| one }\nend\n", "Q.new.run", "Q#run"]
].freeze
