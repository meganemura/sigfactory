# frozen_string_literal: true

# Run with --env SIGFACTORY_RECORD_RESULTS=1: a call may take the hash of a record where it is made, and a
# value with no type leaves its own key untyped alone. The first cases keep a type; in the rest the call
# keeps the hash under another name while something typed still holds it, or the checker prints a type for a
# value of which it did not read a part.
ROW = "class Q\n  def row = { id: 1, name: \"a\" }\n"
CASES = [
  ["handed to a library's method", "#{ROW}  def run = format(\"%p\", row)\nend\n", "Q.new.row", "Q#row"],
  ["handed as a keyword", "#{ROW}  def run(x) = x.render(json: row)\nend\n", "Q.new.row", "Q#row"],
  ["handed and read elsewhere", "#{ROW}  def run(x)\n    x.keep(row)\n    row[:id]\n  end\nend\n", "k = Object.new; def k.keep(h) = h.clear; Q.new.run(k)", "Q#run"],
  ["one value with no type", "class Q\n  def row(x) = { id: x, name: \"a\" }\n  def run = row(1)[:name]\nend\n", "Q.new.run", "Q#run"],
  ["no value with a type", "class Q\n  def row(x) = { id: x }\nend\n", "Q.new.row(:b)", "Q#row"],
  ["a value of two arms", "class Q\n  def row(x) = { id: x ? x : 1, name: x }\n  def run(x) = row(x)[:id]\nend\n", "Q.new.run(:b)", "Q#run"],
  ["a value by an overload", "class Q\n  def row(x) = { id: Array(x), name: x }\n  def run(x) = row(x)[:id]\nend\n", "Q.new.run(:b)", "Q#run"],
  ["a value of a local", "class Q\n  def row(x)\n    n = 1\n    [1].each { n = x }\n    { id: n, name: x }\n  end\n  def run(x) = row(x)[:id]\nend\n", "Q.new.run(:b)", "Q#run"],
  ["a value of a hash", "class Q\n  def row(x) = { id: { a: 1, b: x }.values, name: x }\n  def run(x) = row(x)[:id].last\nend\n", "Q.new.run(:b)", "Q#run"],
  ["a value of a variable that a caller sets", "class Q\n  def initialize = @n = 1\n  attr_writer :n\n  def row(x) = { id: @n, name: x }\n  def run(x) = row(x)[:id]\nend\n", "q = Q.new; q.n = :b; q.run(1)", "Q#run"],
  ["other values at two exits", "class Q\n  def row(x)\n    return { id: x, name: \"a\" } if x\n    { id: 1, name: x }\n  end\n  def run(x) = row(x)[:id]\nend\n", "Q.new.run(:b)", "Q#run"],
  ["a method of the code keeps it", "#{ROW}  def run = takes(row)\n  def takes(h)\n    $kept = h\n    $kept[:id] = :b\n    h[:id]\n  end\nend\n", "Q.new.run", "Q#takes"],
  ["a private method keeps it", "#{ROW}  def run = takes(row)\n  private def takes(h)\n    $kept = h\n    $kept[:id] = :b\n    h[:id]\n  end\nend\n", "Q.new.run", "Q#run"],
  ["a method by a name keeps it", "#{ROW}  def run = send(:takes, row)\n  private def takes(h)\n    $kept = h\n    $kept[:id] = :b\n    h[:id]\n  end\nend\n", "Q.new.run", "Q#run"],
  ["a parent keeps it", "class P\n  def takes(h)\n    $kept = h\n    $kept[:id] = :b\n    h[:id]\n  end\nend\nclass Q < P\n  def row = { id: 1, name: \"a\" }\n  def takes(h) = super(row)\nend\n", "Q.new.takes(1)", "Q#takes"],
  ["an initializer keeps it", "class P\n  def initialize(h)\n    $kept = h\n    $kept[:id] = :b\n    @id = h[:id]\n  end\n  attr_reader :id\nend\n#{ROW}  def run = P.new(row).id\nend\n", "Q.new.run", "Q#run"],
  ["a member of a struct", "P = Struct.new(:h)\n#{ROW}  def run\n    p = P.new(row)\n    q = p.h\n    p.to_a.first[:id] = :b\n    q[:id]\n  end\nend\n", "Q.new.run", "Q#run"],
  ["a default of a parameter", "#{ROW}  def takes(h = row)\n    $kept = h\n    $kept[:id] = :b\n    h[:id]\n  end\nend\n", "Q.new.takes", "Q#takes"],
  ["instance_variable_set gives it back", "#{ROW}  def run\n    h = instance_variable_set(:@kept, row)\n    instance_variable_get(:@kept)[:id] = :b\n    h[:id]\n  end\nend\n", "Q.new.run", "Q#run"],
  ["a method gives what instance_variable_set gives", "#{ROW}  def both = instance_variable_set(:@kept, row)\n  def run\n    h = both\n    instance_variable_get(:@kept)[:id] = :b\n    h[:id]\n  end\nend\n", "Q.new.run", "Q#run"],
  ["a write in an argument", "#{ROW}  LIST = []\n  def run\n    h = (LIST[0] = row)\n    LIST[0][:id] = :b\n    h[:id]\n  end\nend\n", "Q.new.run", "Q#run"],
  ["store gives it back", "#{ROW}  HELD = {}\n  def run\n    h = HELD.store(:a, row)\n    HELD[:a][:id] = :b\n    h[:id]\n  end\nend\n", "Q.new.run", "Q#run"],
  ["a list of it", "#{ROW}  def run\n    list = [].push(row)\n    list.last[:id] = :b\n    list.last[:id]\n  end\nend\n", "Q.new.run", "Q#run"],
  ["two places of a list", "#{ROW}  def run\n    list = Array.new(2, row)\n    list.first[:id] = :b\n    list.last[:id]\n  end\nend\n", "Q.new.run", "Q#run"],
  ["a block takes it back", "#{ROW}  def run\n    [1].each_with_object(row) do |_, h|\n      $kept = h\n      $kept[:id] = :b\n      return h[:id]\n    end\n  end\nend\n", "Q.new.run", "Q#run"],
  ["each_with_object gives it back", "#{ROW}  def run\n    h = [1].each_with_object(row) { |_, g| $kept = g }\n    $kept[:id] = :b\n    h[:id]\n  end\nend\n", "Q.new.run", "Q#run"],
  ["inject gives it back", "#{ROW}  def run = [1].inject(row) { |h, _| h.merge!(id: :b) }[:id]\nend\n", "Q.new.run", "Q#run"],
  ["a default of fetch", "#{ROW}  def run\n    h = [].fetch(1, row)\n    $kept = h\n    $kept[:id] = :b\n    h[:id]\n  end\nend\n", "Q.new.run", "Q#run"],
  ["an instance_exec", "#{ROW}  def run\n    instance_exec(row) do |h|\n      $kept = h\n      $kept[:id] = :b\n      h[:id]\n    end\n  end\nend\n", "Q.new.run", "Q#run"],
  ["a defined method", "#{ROW}  define_method(:takes) do |h|\n    $kept = h\n    $kept[:id] = :b\n    h[:id]\n  end\n  def run = takes(row)\nend\n", "Q.new.run", "Q#run"],
  ["a method object", "#{ROW}  def run = method(:takes).call(row)\n  def takes(h)\n    $kept = h\n    $kept[:id] = :b\n    h[:id]\n  end\nend\n", "Q.new.run", "Q#run"],
  ["a local handed on", "#{ROW}  def run(x)\n    h = row\n    x.keep(h)\n    h[:id]\n  end\nend\n", "k = Object.new; def k.keep(h) = h[:id] = :b; Q.new.run(k)", "Q#run"],
  ["one of two handed on", "#{ROW}  def run(x)\n    h = row\n    x.keep(x ? h : row)\n    h[:id]\n  end\nend\n", "k = Object.new; def k.keep(h) = h[:id] = :b; Q.new.run(k)", "Q#run"],
  ["two calls on a line", "#{ROW}  def run(x)\n    h = row\n    x.keep(row); x.keep(h)\n    h[:id]\n  end\nend\n", "k = Object.new; def k.keep(h) = h[:id] = :b; Q.new.run(k)", "Q#run"],
  ["another method of the name memoizes", "#{ROW}end\nclass P\n  def row = @row ||= Q.new.row\n  def run(x)\n    h = row\n    x.keep(row)\n    h[:id]\n  end\nend\n", "k = Object.new; def k.keep(h) = h[:id] = :b; P.new.run(k)", "P#run"],
  ["a test before a call of it", "class Q\n  def row(x)\n    { id: 1, name: \"a\" } if x\n  end\n  def run = row(true) && row(true)[:name]\nend\n", "Q.new.run", "Q#run"]
].freeze
