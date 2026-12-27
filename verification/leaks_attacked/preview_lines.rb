require "json"; require "tmpdir"
dir = ARGV[0]; $LOAD_PATH.unshift "#{dir}/test"; require "minitest"; Minitest.singleton_class.define_method(:autorun) {}
require "#{dir}/test/test_helper"
R = "require \"desk\"\nclass B\n def go\n  d = Desk.new(JSON.parse('1'))\n  d.label(JSON.parse('2'))\n  d.name = JSON.parse('3')\n  d.size = JSON.parse('3')\n  d.kw(k: JSON.parse('4'))\n  d.rest(JSON.parse('5'), JSON.parse('6'))\n  d.each { |x| x }\n  Desk.make(JSON.parse('7'))\n  d.opts(a: JSON.parse('8'))\n  d.twice(JSON.parse('9'))\n  Pair.new(JSON.parse('10'), 1)\n end\nend\n"
D = "require \"json\"\nclass Desk\n LIST = JSON.parse('[]')\n attr_accessor :name\n attr_writer :size\n def initialize(n) = @n = n\n def label(x) = @label = x\n def kw(k:) = k.upcase\n def rest(*r) = r.join\n def opts(**o) = o.size\n def each = yield(JSON.parse('1'))\n def self.make(q) = @last = q\n def twice(t) = t\n def total = JSON.parse('1')\n def self.sum = JSON.parse('1')\nend\nclass Pair\n def initialize(a, b)\n  @a = a\n  @b = b\n end\nend\n"
S = "class Desk\n  LIST: Array[Integer]\n  @n: String\n  @label: String\n  self.@last: String\n  attr_accessor name: String\n  attr_writer size: Integer\n  def initialize: (String n) -> void\n  def label: (String x) -> String\n  def kw: (k: String) -> String\n  def rest: (*String r) -> String\n  def opts: (**Integer o) -> Integer\n  def each: () { (Integer) -> untyped } -> untyped\n  def self.make: (String q) -> String\n  def twice: (String t) -> String | (Integer t) -> Integer\n  def total: () -> Integer\n  def self.sum: () -> Integer\n  alias all total\nend\n"
S2 = "class Pair\n  @a: String\n  @b: Integer\n  def initialize: (String a, Integer b) -> void\nend\n"
FILES = { "lib/desk.rb" => D, "lib/b.rb" => R, "sig/hand/desk.rbs" => S, "sig/hand/pair.rbs" => S2, "lib/bad.rb" => "def x(\n", "desk.gemspec" => 'Gem::Specification.new { |s| s.name = "desk"; s.version = "1.0"; s.summary = "D"; s.authors = ["N"]; s.files = ["lib/desk.rb"] }', "Steepfile" => "target :lib do\n  check \"lib\"\n  signature \"sig\"\nend\n", "config/sigfactory.rb" => "Sigfactory.infer_types = true\n" }
Dir.mktmpdir do |d|
  FILES.each { |p, t| q = File.join(d, p); FileUtils.mkdir_p(File.dirname(q)); File.write(q, t) }
  go = ->(*a) { s, o, e = Shop.sigfactory(d, "assumed", "--leaks", "--preview", "--json", *a); [s, o, e.gsub(d, "D")] }
  sets = ->(tag) {
    puts "#{tag} all #{(w = go.()).inspect}"
    whole = JSON.parse(w[1])["claims"]
    sg = %w[sig/hand/desk.rbs sig/hand/pair.rbs].flat_map { |f| (1..20).map { "#{f}:#{_1}" } }
    sg.each { |l| r = go.(l); puts "#{tag} #{l} #{r.inspect}"; next unless r[0] == 0; f, n = l.split(":"); same = JSON.parse(r[1])["claims"] == whole.select { _1["path"] == f && _1["line"] == n.to_i }; puts "  PART #{same}" }
    [["sig/hand/desk.rbs", "sig/hand/desk.rbs:1"], ["sig/hand/pair.rbs:4", "sig/hand/desk.rbs:16", "sig/hand/pair.rbs:4"], ["sig/hand/pair.rbs:40", "sig/hand/desk.rbs:99"], ["sig/hand/desk.rbs:0"], ["sig/hand/desk.rbs:009"], ["lib/desk.rb"], ["sig/hand/nope.rbs:1"]].each { |a| puts "#{tag} #{a} #{go.(*a).inspect}" }
  }
  sets.("fresh")
  Shop.sigfactory(d, "rbs"); puts "kept #{File.file?("#{d}/.sigfactory/results.json")}"; sets.("kept")
  File.write("#{d}/lib/b.rb", R.sub("'2'", "'22'").sub("d.kw", "d.nope; d.kw")); sets.("stale")
end
