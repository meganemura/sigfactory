# frozen_string_literal: true

# Random bodies of initialize that write @top somewhere in them, each a class of its own in one plain project. Ruby runs each body many times with
# chance in its conditions, and a class whose reader gave nil where its type has none is printed.
#
#   CHECKOUT=<sigfactory> bundle exec ruby at_random.rb SEED [COUNT]
require "json"
require "tmpdir"
require "open3"
require "timeout"

CHECKOUT = ENV.fetch("CHECKOUT")
R = Random.new(ARGV.fetch(0).to_i)
COUNT = (ARGV[1] || 150).to_i
pick = ->(*all) { all[R.rand(all.size)] }
value = nil
body = nil
# An expression: the write, a way out, or a plain one inside another.
value = lambda do |deep, loops|
  return pick.("1", "1", "(\n@top = 1\n)", "(\n@top = 1\n)", "(return if flip; 1)", "(@seen = @top; 1)", loops ? "(break if flip; 1)" : "1", loops ? "(next if flip; 1)" : "1") if deep.zero?

  v = -> { value.(deep - 1, loops) }
  pick.(
    -> { "($one ||= #{v.()})" }, -> { "($one &&= #{v.()})" }, -> { "[#{v.()}, #{v.()}]" }, -> { "{ a: #{v.()}, **{ b: #{v.()} } }" }, -> { "\"\#{#{v.()}}\"" },
    -> { "(flip && #{v.()})" }, -> { "(#{v.()} || #{v.()})" }, -> { "(flip ? #{v.()} : #{v.()})" }, -> { "maybe&.push(#{v.()})" }, -> { "[1].push(#{v.()}, *#{v.()})" },
    -> { "(list[(#{v.()}; 0)], two = #{v.()}, 2)" }, -> { "(list[(#{v.()}; 0)] ||= #{v.()})" }, -> { "(#{v.()} rescue #{v.()})" },
    -> { "(@seen = #{v.()})" }, -> { "(self.other = #{v.()})" }, -> { "(#{v.()}..#{v.()}).class" }, -> { "defined?(#{v.()})" }, -> { "(not #{v.()})" }, -> { "(#{v.()} in Integer)" }
  ).call
end
body = lambda do |deep, loops|
  Array.new(R.rand(1..2)) do
    next value.(1, loops) if deep.zero?

    s = -> { body.(deep - 1, loops) }
    v = -> { value.(R.rand(2), loops) }
    pick.(
      -> { value.(2, loops) }, -> { "if #{v.()} then #{s.()} else #{s.()} end" }, -> { "#{s.()} if flip" }, -> { "unless flip then #{s.()} end" },
      -> { "case #{v.()}\nwhen 1, #{v.()} then #{s.()}\nwhen #{v.()} then #{s.()}\nelse #{s.()}\nend" },
      -> { "case #{v.()}\nin Integer if #{v.()} then #{s.()}\nin _ then #{s.()}\nend" },
      -> { "while (#{value.(1, true)}; flip) do #{body.(deep - 1, true)} end" }, -> { "begin\n#{body.(deep - 1, true)}\nend while (#{value.(1, true)}; flip)" },
      -> { "for a in [1].first(flip ? 1 : 0) do #{body.(deep - 1, true)} end" },
      -> { "begin\nraise \"a\" if flip\n#{s.()}\nrescue *(#{v.()}; [StandardError])\n#{s.()}\nelse\n#{s.()}\nensure\n#{v.()}\nend" },
      -> { "begin\n#{s.()}\nensure\n#{s.()}\nend" }
    ).call
  end.join("\n")
end
KERNEL = "  def flip = $flips.rand(2).zero?\n  def maybe = flip ? [] : nil\n  attr_writer :other\n"
sources = Array.new(COUNT) do |i|
  "class Rnd#{i}\n  def initialize\n    $one = flip ? 1 : nil\n    list = [flip ? 1 : nil]\n    #{body.(2, false)}\n    #{"@top = 1" if R.rand(4).zero?}\n  end\n  def go = @top\n  def see = @seen\n  private\n#{KERNEL}end\n"
end
sources = sources.select do |text|
  RubyVM::InstructionSequence.compile(text)
rescue SyntaxError
  false
end
sources << "class Rnd#{COUNT}\n  def initialize = @top = 1\n  def go = @top\nend\n"

$flips = Random.new(1)
seen = {}
sources.each do |text|
  name = text[/class (\w+)/, 1]
  Object.class_eval(text)
  gave = Array.new(150) { Timeout.timeout(1) { o = Object.const_get(name).new; [o.go, (o.see if o.respond_to?(:see))] } rescue nil }.compact
  seen[name] = [gave.map { _1[0].class }.uniq, gave.map { _1[1].class }.uniq, text]
end

Dir.mktmpdir do |dir|
  Dir.mkdir("#{dir}/lib")
  Dir.mkdir("#{dir}/config")
  File.write("#{dir}/rnd.gemspec", "Gem::Specification.new { |s| s.name = \"rnd\"; s.version = \"0\"; s.summary = \"x\"; s.authors = [\"x\"]; s.files = [] }\n")
  File.write("#{dir}/config/sigfactory.rb", "Sigfactory.infer_types = true\n")
  File.write("#{dir}/Steepfile", "target(:lib) { signature \"sig\"; check \"lib\" }\n")
  sources.each { |text| File.write("#{dir}/lib/#{text[/class (\w+)/, 1].downcase}.rb", text) }
  said, = Open3.capture2e("ruby", "-W0", "-I#{CHECKOUT}/lib", "#{CHECKOUT}/exe/sigfactory", "rbs", chdir: dir)
  file = "#{dir}/.sigfactory/results.json"
  abort(said) unless File.exist?(file)
  rows = JSON.parse(File.read(file))["methods"].to_h { [[_1["owner"].delete_prefix("::"), _1["name"]], _1["type"]] }
  JSON.parse(File.read(file))["variables"].select { _1["type"].nil? }.map { _1["reason"].to_s.gsub(/\d+/, "N")[0, 170] }.tally.sort_by { -_2 }.first(4).each { puts _1.join(" x") } if ENV["WHY"]
  puts JSON.parse(File.read(file))["methods"].last(3).to_s, said[-300..] if ENV["WHY"]
  typed = wrong = 0
  seen.each do |name, (go, see, text)|
    [["go", go], ["see", see]].each do |method, gave|
      type = rows[[name, method]] or next
      typed += 1
      next if !gave.include?(NilClass) || type.match?(/nil|\?|untyped/)

      wrong += 1
      puts "WRONG #{name}##{method} #{type} gave #{gave}", text
    end
  end
  sure = rows.count { |(_, method), type| method == "go" && type == "::Integer" }
  puts "seed #{ARGV[0]}: #{sources.size} classes, #{typed} typed readers (#{sure} of go with no nil), #{wrong} wrong"
end
