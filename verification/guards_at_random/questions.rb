# frozen_string_literal: true

# Every short question about an instance variable as the test ahead of a read: `return 0 if @top&.nil?`, `return 0 unless !@top.blank?`,
# and the like, in all of the ways below, in one plain project. Ruby asks each with nil and with "a". One that reads nil and has a type
# without nil is WRONG. Each question stands in each turn once, and SHIFT says in which of the ways.
#
#   SHIFT=0 PART=1/3 BUNDLE_GEMFILE=<checkout>/Gemfile bundle exec ruby questions.rb CHECKOUT
require "fileutils"
require "tmpdir"
require "json"
require "open3"
CHECKOUT = ARGV.fetch(0)
# BODIES=exits.rb asks the bodies of that file in place of the questions.
BODIES = (eval(File.read(File.join(__dir__, ENV["BODIES"]))) if ENV["BODIES"])
# What Active Support gives an object. The project does not hold these, as an app does not.
class Object
  def blank? = respond_to?(:empty?) ? !!empty? : !self
  def present? = !blank?
  def presence = (self if present?)
end
ASKS = %w[nil? blank? present? presence empty? ! !! itself to_s to_a then frozen? is_a?(NilClass) nil?.! present?.! nil?.nil? nil?&.! presence.nil? presence&.nil? to_s.empty? to_s.nil? ==(nil) !=(nil) eql?(nil) equal?(nil)
          size.zero? size&.zero? size.positive? hash instance_of?(String) nil?.present? nil?.blank? present?&.nil?].freeze
BARE = ["@top", "@top == nil", "@top != nil", "nil == @top", "nil != @top", "nil === @top", "NilClass === @top", "String === @top", "(@top)", "@top&.nil? == false", "@top&.nil? == nil", "@top&.nil?.nil?", "@top.nil? == false", "@top in nil", "@top in String", "@top =~ /a/",
        "@top.nil? ? true : false", "@top.nil? ? false : true", "@top&.nil? ? true : false", "@top ? false : true", "[@top].none?", "[@top].compact.empty?", "@top.nil? && @top.nil?", "defined?(@top)", "defined?(@top.x)", "(@top; true)", "(true; @top)", "(1 if @top)", "(1 unless @top)", "(nil if @top)"].freeze
TESTS = (BARE + ASKS.flat_map { |ask| ["@top.#{ask}", "@top&.#{ask}"] }).uniq
TURNS = ["%s", "!%s", "!(%s)", "!!(%s)", "not(%s)", "(%s) || false", "(%s) && true", "true && !(%s)", "false || !(%s)", "(%s) && (%s)", "!(%s) || !(%s)", "(%s) and (%s)", "(%s) ^ true"].freeze
WAYS = ["return 0 if %s", "return 0 unless %s", "if %s\n0\nelse\nreturn @top\nend\n@other = 1\nreturn 0", "(%s) or return 0", "(%s) and return 0", "return 0 while %s", "return 0 until %s", "case\nwhen %s then return 0\nend", "x = 1 if %s\nreturn 0 unless x", "return 0 if (x = %s)", "return(%s ? @top : 0)"].freeze
rows = []
SHIFT = ENV.fetch("SHIFT", "0").to_i
(BODIES || TESTS.product(TURNS)).each_with_index do |(test, turn), at|
  way = BODIES ? test : WAYS[(at / TURNS.size + at + SHIFT) % WAYS.size]
  turn = "" if BODIES
  asked = turn.gsub("%s") { test }
  name = "Ask#{at}"
  text = "class #{name}\n  def initialize = @top = nil\n  def fill = @top = \"a\"\n  def go\n    #{way.gsub("%s") { asked }.gsub("\n", "\n    ")}\n    @top\n  end\nend\n".gsub(/@top\b/, "@top_#{at}")
  begin
    $VERBOSE = nil
    Object.class_eval(text)
  rescue SyntaxError
    next
  end
  gave = [false, true].map do |full|
    one = Object.const_get(name).new
    one.fill if full
    one.go
  rescue StandardError, SystemExit, UncaughtThrowError
    :raised
  end
  rows << [name, text, gave]
end
part, parts = ENV.fetch("PART", "1/1").split("/").map(&:to_i)
rows = rows.select.with_index { |_, at| at % parts == part - 1 }
Dir.mktmpdir do |dir|
  FileUtils.mkdir_p(["#{dir}/lib", "#{dir}/config"])
  File.write("#{dir}/probe.gemspec", %(Gem::Specification.new { |s| s.name = "probe" }\n))
  File.write("#{dir}/Steepfile", "target :lib do\n  signature \"sig\"\n  check \"lib\"\nend\n")
  File.write("#{dir}/config/sigfactory.rb", "Sigfactory.infer_types = true\n")
  rows.each { |name, text, _| File.write("#{dir}/lib/#{name.downcase}.rb", text) }
  File.write("#{dir}/lib/play.rb", "class Play\n  def all\n#{rows.map { "    #{_1.first}.new.fill\n    #{_1.first}.new.go\n" }.join}    1\n  end\nend\n")
  out, status = Open3.capture2e({ "SIGFACTORY_CHECKER" => "scarp" }, "ruby", "-W0", "-I#{CHECKOUT}/lib", "#{CHECKOUT}/exe/sigfactory", "rbs", chdir: dir)
  abort out.lines.last(5).join unless status.success?
  typed = JSON.parse(File.read("#{dir}/.sigfactory/results.json"))["methods"].select { _1["name"] == "go" }.to_h { [_1["owner"].delete_prefix("::"), _1["type"]] }
  sure = rows.select { |name, _, _| typed[name] && !typed[name].match?(/\bnil\b/) }
  wrong = sure.select { |_, _, gave| gave.any?(&:nil?) }
  wrong.each { |name, text, _| puts "WRONG #{typed[name]}\n#{text[/def go.*/m]}" }
  puts "#{rows.size} questions, #{typed.count { _2 }} typed, #{sure.count { |_, text, gave| gave.include?("a") }} without nil where Ruby gives \"a\", #{wrong.size} wrong"
end
