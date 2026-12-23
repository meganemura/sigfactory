# frozen_string_literal: true

# Run with --env SIGFACTORY_RECORD_RESULTS=1. A method gives a hash whose keys are written out, and code of
# the app changes the hash, or another name of it, while a value of the record's type is still read. A key
# may keep its type only where no such change is there; the `control` rows must keep a type.
# The first list changes one plain hash in many ways. The second changes hashes whose values the checkers
# print in other ways, since the change is found by the printed type.
ROW = "class Q\n  def row = { id: 1, name: \"a\" }\n"
RUN = lambda { |body, more = ""| "#{more}#{ROW}  def run(x = nil)\n    #{body.gsub("\n", "\n    ")}\n  end\nend\n" }
WAYS = {
  "control: a read" => "h = row\nh[:id]",
  "or-write of a key" => "h = row\nh[:id] ||= :b\nh[:id] = :b if x.nil?\nh[:id]",
  "and-write of a key" => "h = row\nh[:id] &&= :b\nh[:id]",
  "operator write of a key" => "h = row\nh[:id] += 0.5\nh[:id]",
  "multiple write of a key" => "h = row\nh[:id], _y = :b, 1\nh[:id]",
  "splat write of a key" => "h = row\n*h[:id] = :b\nh[:id]",
  "nested write of a key" => "h = row\n(h[:id], _y), _z = [:b, 1], 1\nh[:id]",
  "for with a key" => "h = row\nfor h[:id] in [:b] do end\nh[:id]",
  "rescue into a key" => "h = row\nbegin\n  raise 'a'\nrescue => h[:id]\nend\nh[:id]",
  "safe write" => "h = row\nh&.store(:id, :b)\nh[:id]",
  "written as a call" => "h = row\nh.[]=(:id, :b)\nh[:id]",
  "eval of a string" => "h = row\neval('h[:id] = :b')\nh[:id]",
  "the binding" => "h = row\nbinding.local_variable_get(:h)[:id] = :b\nh[:id]",
  "the binding handed on" => "h = row\nspoil(binding)\nh[:id]",
  "the binding of a block" => "h = row\nproc {}.binding.local_variable_get(:h).clear\nh[:id]",
  "a method made here" => "h = row\ndefine_singleton_method(:peek) { h }\npeek[:id] = :b\nh[:id]",
  "a block's value" => "h = row\n[1].map { h }.first[:id] = :b\nh[:id]",
  "a lambda's value" => "h = row\nf = -> { h }\nf.()[:id] = :b\nh[:id]",
  "a break's value" => "h = row\nloop { break h }[:id] = :b\nh[:id]",
  "a thread's value" => "h = row\nThread.new { h }.value[:id] = :b\nh[:id]",
  "for over a list" => "h = row\nfor g in [h] do g[:id] = :b end\nh[:id]",
  "a splat" => "h = row\ng, = *[h]\ng[:id] = :b\nh[:id]",
  "a pattern" => "h = row\nh => Hash => g\ng[:id] = :b\nh[:id]",
  "case in" => "h = row\ncase h\nin { id: Integer } => g then g[:id] = :b\nend\nh[:id]",
  "case in with the same name" => "row => h\ng = h\ng[:id] = :b\nh[:id]",
  "a ternary" => "h = row\n(x ? {} : h)[:id] = :b\nh[:id]",
  "parentheses" => "h = row\n(h)[:id] = :b\nh[:id]",
  "a begin" => "h = row\nbegin; h; end[:id] = :b\nh[:id]",
  "a nil default" => "h = nil\nh ||= row\ng = h\ng[:id] = :b\nh[:id]",
  "an it" => "h = row\nh.then { it[:id] = :b }\nh[:id]",
  "delete_if" => "h = row\nh.delete_if { true }\nh[:id]",
  "compact!" => "h = row\nh.compact!\nh.replace(id: :b)\nh[:id]",
  "raised" => "h = row\nbegin\n  raise ArgumentError.new(h)\nrescue => e\n  e.message\nend\nh[:id]",
  "a heredoc" => "h = row\n\"\#{h.clear}\"\nh[:id]",
  "in a condition" => "h = row\nreturn 1 if h.clear.nil?\nh[:id]",
  "in an ensure" => "h = row\nbegin\n  1\nensure\n  h[:id] = :b\nend\nh[:id]",
  "each_with_object into a pattern" => "[1].each_with_object(row) { |_, g| $kept = g } => h\n$kept[:id] = :b\nh[:id]",
  "each_with_object into two" => "h, _y = [1].each_with_object(row) { |_, g| $kept = g }, 1\n$kept[:id] = :b\nh[:id]",
  "a default of a block's parameter" => "f = ->(g = row) { $kept = g; $kept[:id] = :b; g[:id] }\nf.call",
  "a multiple write into a global" => "$kept, _y = (h = row), 1\n$kept[:id] = :b\nh[:id]",
  "a multiple write into a variable" => "@kept, _y = (h = row), 1\n@kept[:id] = :b\nh[:id]",
  "each_pair with a block's method" => "h = row\nh.each_pair(&method(:puts))\nh.keys.each { |k| h.delete(k) }\nh[:id]",
  "ObjectSpace" => "h = row\nObjectSpace.each_object(Hash) { |g| g[:id] = :b if g.equal?(h) }\nh[:id]"
}.freeze
SHAPES = {
  "an Integer or a String" => "x ? 1 : \"a\"", "an Integer or nil" => "x ? 1 : nil", "a Symbol" => ":a", "a class" => "String", "a bool" => "x.nil?", "true" => "true",
  "a Float or a Symbol or nil" => "x ? (x == 1 ? 1.5 : :a) : nil", "nil" => "nil", "a Range" => "(1..2)", "a Time" => "Time.now", "an own object" => "Q.new", "self" => "self",
  "a class or nil" => "x ? String : nil", "no type" => "x", "a Proc" => "-> { 1 }", "a Regexp" => "/a/", "a list" => "[1]"
}.freeze
KEYS = { "a plain key" => ["id", ":id"], "a key in quotes" => ["\"data-id\"", ":\"data-id\""], "a key that ends with ?" => ["a?", ":a?"], "a word of Ruby" => ["if", ":if"],
         "a constant's name" => ["Id", ":Id"], "a key with ä" => ["ä", ":ä"], "an operator in quotes" => ["\"+\"", ":+"], "a key that ends with =" => ["\"a=\"", ":a="] }.freeze
CASES = (
  WAYS.map { |name, body| [name, RUN.call(body, ""), "Q.new.run", "Q#run"] } +
  SHAPES.flat_map do |name, value|
    text = "class Q\n  def row(x) = { id: 1, more: #{value} }\n"
    [["control: #{name}", "#{text}end\n", "Q.new.row(1)", "Q#row"],
     ["#{name}, changed", "#{text}  def run(x)\n    h = row(x)\n    h[:id] = :b\n    h[:id]\n  end\nend\n", "Q.new.run(1)", "Q#run"],
     ["#{name}, tested and changed", "#{text}  def run(x)\n    h = row(x)\n    h[:id] = :b if h[:more]\n    h[:id] = :b\n    h[:id]\n  end\nend\n", "Q.new.run(1)", "Q#run"]]
  end +
  KEYS.map { |name, (key, read)| [name, "class Q\n  def row = { #{key}: 1, z: \"a\" }\n  def run\n    h = row\n    h[#{read}] = :b\n    h[#{read}]\n  end\nend\n", "Q.new.run", "Q#run"] } +
  [
    ["super with no arguments", "class P\n  def takes(h) = h[:id] = :b\nend\nclass Q < P\n  def row = { id: 1, name: \"a\" }\n  def takes(h = row)\n    super\n    h[:id]\n  end\nend\n", "Q.new.takes", "Q#takes"],
    ["super with it", "class P\n  def run(h) = h[:id] = :b\nend\nclass Q < P\n  def row = { id: 1, name: \"a\" }\n  def run\n    h = row\n    super(h)\n    h[:id]\n  end\nend\n", "Q.new.run", "Q#run"],
    ["super with no arguments, a write", "class P\n  def run(h) = h[:id] = :b\nend\nclass Q < P\n  def row = { id: 1, name: \"a\" }\n  def run(h)\n    h = row\n    super\n    h[:id]\n  end\nend\n", "Q.new.run(1)", "Q#run"],
    ["super with no arguments, a keyword", "class P\n  def run(h:) = h[:id] = :b\nend\nclass Q < P\n  def row = { id: 1, name: \"a\" }\n  def run(h: nil)\n    h = row\n    super\n    h[:id]\n  end\nend\n", "Q.new.run", "Q#run"],
    ["a struct by []", "P = Struct.new(:h)\n#{ROW}  def run\n    p = P[row]\n    q = p.h\n    p.to_a.first[:id] = :b\n    q[:id]\n  end\nend\n", "Q.new.run", "Q#run"],
    ["a hook that memoizes each method", "class Q\n  def self.method_added(name)\n    return if @busy\n    @busy = true\n    old = instance_method(name)\n    kept = {}\n    define_method(name) { |*a| kept[name] ||= old.bind_call(self, *a) }\n    @busy = false\n  end\n  def row = { id: 1, name: \"a\" }\n  def spoil(x) = x.public_send(\"r\" + \"ow\")[:id] = :b\nend\n", "q = Q.new; q.spoil(q); q.row", "Q#row"],
    ["every method memoized", "#{ROW}  instance_methods(false).each do |name|\n    old = instance_method(name)\n    kept = nil\n    define_method(name) { kept ||= old.bind_call(self) }\n  end\nend\n", "Q.new.row[:id] = :b; Q.new.row", "Q#row"],
    ["a module put before it memoizes", "module M\n  def row = @@row ||= super\nend\n#{ROW}  prepend M\nend\n", "Q.new.row[:id] = :b; Q.new.row", "Q#row"],
    ["a child memoizes in a global", "#{ROW}end\nclass R < Q\n  def row = $row ||= super\nend\n", "R.new.row[:id] = :b; R.new.row", "Q#row"],
    ["yielded and kept", "#{ROW}  def each_row = yield(row)\n  def run\n    each_row do |h|\n      $kept = h\n      $kept[:id] = :b\n      return h[:id]\n    end\n  end\nend\n", "Q.new.run", "Q#run"],
    ["Hash asked by an own []", "class Hash\n  alias old_get []\n  def [](key) = old_get(key).to_s\nend\n#{ROW}  def run = row[:id]\nend\n", "Q.new.run", "Q#run"],
    ["Hash asked by an own dig", "module Deep\n  def dig(*) = :b\nend\nHash.class_eval { prepend Deep }\n#{ROW}  def run = row.dig(:id)\nend\n", "Q.new.run", "Q#run"]
  ]
).freeze
