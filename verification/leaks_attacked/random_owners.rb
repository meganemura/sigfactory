# frozen_string_literal: false

# The survey of own methods over random classes and modules, as one line a seed.
# ruby random_owners.rb CHECKOUT OUT SEED... in the bundle of the checkout; compare the files of two checkouts.
require "digest"; require "tmpdir"
dir, out, *seeds = ARGV; $LOAD_PATH.unshift "#{dir}/test"; require "minitest"; Minitest.singleton_class.define_method(:autorun) {}
require "#{dir}/test/test_helper"; require "sigfactory/workspace"; require "sigfactory/signatures"
OUT = File.open(out, "a"); OUT.sync = true; $over = $repl = $fam = $n = 0
Sigfactory::Signatures::Writer.prepend(Module.new { def own_methods(...) = super.tap { |r| File.write("/tmp/own-#{$tag}.last", r.map(&:inspect).join("\n")) } })
def program(r)
  mods = (1..10).map { "M#{_1}" }; cls = (1..22).map { "C#{_1}" }; ms = %w[go name to_s size title call]
  d = ->(n = 3) { ms.sample(1 + r.rand(n), random: r).map { |m| k = r.rand(8); k == 0 ? "  def self.#{m} = super\n" : k == 1 ? "  def self.#{m} = 1\n" : k == 2 ? "  def #{m} = super\n" : "  def #{m} = #{["1", ":a", "nil", "\"s\"", "go2(1)"].sample(random: r)}\n" }.join }
  files = {}
  mods.each_with_index { |m, i| inc = i > 0 && r.rand(3) == 0 ? "  include #{mods[r.rand(i)]}\n" : ""; files["lib/#{m.downcase}.rb"] = "module #{m}\n#{inc}#{d.()}end\n" }
  cls.each_with_index { |c, i| sup = i > 0 && r.rand(2) == 0 ? " < #{cls[r.rand(i)]}" : (r.rand(9) == 0 ? " < Struct.new(:title)" : r.rand(14) == 0 ? " < Class.new(C1)" : "")
    mix = (0..r.rand(3)).map { "  #{%w[include extend prepend].sample(random: r)} #{mods.sample(random: r)}\n" }.join
    files["lib/#{c.downcase}.rb"] = "class #{c}#{sup}\n#{mix if r.rand(3) > 0}#{d.()}end\n" }
  extra = ["#{cls.sample(random: r)}.class_eval { def title = 2 }", "class #{cls.sample(random: r)}\n  def go = 3\nend", "class #{cls.sample(random: r)}\n  define_method(:size) { 4 }\nend", "#{cls.sample(random: r)}.include(#{mods.sample(random: r)})", "#{cls.sample(random: r)}.new.extend(#{mods.sample(random: r)})", "x = #{cls.sample(random: r)}.new\ndef x.name = 5", "class #{cls.sample(random: r)}\n  alias call size\nend", "#{mods.sample(random: r)}.module_eval do\n  def call = 7\nend", "class << #{cls.sample(random: r)}\n  def name = 8\nend", "K = Class.new(#{cls.sample(random: r)}) { def title = 1 }", "#{cls.sample(random: r)}.prepend(Module.new { def title = 1 })"]
  files["lib/zz.rb"] = extra.sample(r.rand(6), random: r).join("\n") + "\n"
  files
end
seeds.each do |s|
  $tag = "#{File.basename(out)}-#{s}"; r = Random.new(s.to_i)
  Dir.mktmpdir do |t|
    program(r).merge("d.gemspec" => 'Gem::Specification.new { |s| s.name = "d"; s.version = "1.0"; s.summary = "D"; s.authors = ["N"]; s.files = ["lib/m1.rb"] }', "Steepfile" => "target :lib do\n  check \"lib\"\n  signature \"sig\"\nend\n", "config/sigfactory.rb" => "Sigfactory.infer_types = true\n").each { |p, x| q = "#{t}/#{p}"; FileUtils.mkdir_p(File.dirname(q)); File.write(q, x) }
    FileUtils.mkdir_p "#{t}/sig"
    st, o, e = Shop.sigfactory(t, "rbs"); last = "/tmp/own-#{$tag}.last"; txt = File.exist?(last) ? File.read(last) : "NONE"
    sig = Dir["#{t}/sig/**/*.rbs"].sort.map { File.read(_1) }.join
    OUT.puts "#{s} #{st} own=#{Digest::MD5.hexdigest(txt)} n=#{txt.lines.size} over=#{txt.scan(/over="/).size} repl=#{txt.scan(/replaced="/).size} fam=#{txt.scan(/family=\["/).size} sig=#{Digest::MD5.hexdigest(sig)} #{e.lines.grep(/rror/).first.to_s[0, 100]}"
  end
end
