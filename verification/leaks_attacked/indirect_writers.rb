# Assignments that call a writer with no plain call in the text, asked with
# --leaks and its preview: ruby indirect_writers.rb CHECKOUT in its bundle.
require "json"; require "tmpdir"
dir = ARGV[0]; $LOAD_PATH.unshift "#{dir}/test"; require "minitest"; Minitest.singleton_class.define_method(:autorun) {}
require "#{dir}/test/test_helper"
D = <<'R'
require "json"
class Desk
  attr_accessor :plain
  class << self
    attr_accessor :kind
  end
end
class Cup
  attr_accessor :plain
end
class Go
  def run(d)
    d.plain = JSON.parse("1")
    d.plain ||= JSON.parse("2")
    d.plain &&= JSON.parse("3")
    d.plain += JSON.parse("4")
    d.plain, x = JSON.parse("5")
    for d.plain in JSON.parse("[6]") do end
    begin; raise "a"; rescue => d.plain; end
    d&.plain ||= JSON.parse("7")
    d
      .plain ||= JSON.parse("8")
    Desk.kind ||= JSON.parse("9")
    Cup.new.plain ||= JSON.parse("10")
    *d.plain, y = JSON.parse("[11]")
    (d.plain, z), w = JSON.parse("[12]")
    [1].each { |q, r = (d.plain ||= 2)| q }
    # d.plain ||= 1
    d.plain == 3
    "#{d.plain ||= 4}"
    d.plain
  end
end
R
S = "class Desk\n  attr_accessor plain: String\n  attr_accessor self.kind: String\nend\nclass Cup\n  attr_accessor plain: untyped\nend\nclass Go\n  def run: (Desk d) -> untyped\nend\n"
Dir.mktmpdir do |d|
  { "lib/desk.rb" => D, "sig/hand/desk.rbs" => S, "desk.gemspec" => 'Gem::Specification.new { |s| s.name = "desk"; s.version = "1.0"; s.summary = "D"; s.authors = ["N"]; s.files = ["lib/desk.rb"] }', "Steepfile" => "target :lib do\n  check \"lib\"\n  signature \"sig\"\nend\n", "config/sigfactory.rb" => "Sigfactory.infer_types = true\n" }.each { |p, t| q = File.join(d, p); FileUtils.mkdir_p(File.dirname(q)); File.write(q, t) }
  [%w[--preview --json], %w[--json]].each { |a| s, o, e = Shop.sigfactory(d, "assumed", "--leaks", *a); puts "#{a} #{s} #{e.lines.grep(/rror/).first}"; if a.size == 2 then JSON.parse(o)["claims"].each { puts "  #{_1.values_at("subject", "open", "writer_sites", "possible_calls").inspect}" } else o.lines.each { r = JSON.parse(_1); puts "  #{r.values_at("subject", "kind", "at", "what").inspect[0, 170]}" } end }
  File.write("#{d}/sig/hand/desk.rbs", S.sub("attr_accessor plain: String", "attr_accessor plain: untyped\n  def plain=: (String v) -> String").sub("  attr_accessor plain: untyped\n  def", "  attr_reader plain: untyped\n  def"))
  s, o, e = Shop.sigfactory(d, "assumed", "--leaks", "--json"); puts "def #{s}"; o.lines.each { r = JSON.parse(_1); puts "  #{r.values_at("subject", "kind", "at", "what").inspect[0, 170]}" }
end
