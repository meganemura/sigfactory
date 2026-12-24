# frozen_string_literal: true

# What `sigfactory check` says where a local that a method calls clears a variable that the method
# tested before. Ruby runs each form first: `raises` is a real NoMethodError on nil, and a check
# that says nothing there missed it. Run from a checkout: `bundle exec ruby called_locals.rb [form...]`.
require "tmpdir"
require "bundler"

CLEARER = "class Clearer\n  def initialize(desk) = @desk = desk\n\n  def call = @desk.clear\nend\n"
CLEAR = "module Clear\n  def self.of(desk) = -> { desk.clear }\nend\n"
FORMS = {
  "right" => ["-> { 1 }", ""],
  "a block" => ["-> { @name = nil }", ""],
  "an object" => ["Clearer.new(self)", CLEARER],
  "self in a local" => ["(desk = self; -> { desk.clear })", ""],
  "self handed on in the block" => ["-> { Clearer.new(self).call }", CLEARER],
  "an object given from outside" => ["(@hook ||= Clearer.new(DESKS.first))", "DESKS = []\n#{CLEARER.sub("def call = @desk.clear", "def call = run\n\n  def run = @desk.clear")}"],
  "a block of another text" => ["Clear.of(self)", CLEAR]
}.freeze

def desk(made) = "class Desk\n  def initialize = @name = nil\n\n  def fill = @name = \"a\"\n\n  def clear = @name = nil\n\n  def after\n    fill\n    hook = #{made}\n    return 0 unless @name\n\n    hook.call\n    @name.size\n  end\nend\n"

checkout = Dir.pwd
FORMS.each do |name, (made, beside)|
  next unless ARGV.empty? || ARGV.include?(name)

  Dir.mktmpdir do |dir|
    Dir.mkdir("#{dir}/lib")
    Dir.mkdir("#{dir}/config")
    File.write("#{dir}/lib/desk.rb", desk(made))
    File.write("#{dir}/lib/beside.rb", beside)
    File.write("#{dir}/desk.gemspec", "Gem::Specification.new { |s| s.name = \"desk\"; s.version = \"1\"; s.summary = \"d\"; s.authors = [\"d\"]; s.files = [\"lib/desk.rb\"] }\n")
    File.write("#{dir}/config/sigfactory.rb", "Sigfactory.infer_types = true\n")
    ran = IO.popen(["ruby", "-W0", "-e", "#{beside}#{desk(made)}begin; DESKS << (desk = Desk.new) if defined?(DESKS); (desk || Desk.new).after; print \"runs\"; rescue NoMethodError; print \"raises\"; end"], &:read)
    said = IO.popen(["sh", "-c", "cd #{dir} && ruby -I#{checkout}/lib #{checkout}/exe/sigfactory init >/dev/null 2>&1; rm -f .sigfactory/baseline.json; ruby -I#{checkout}/lib #{checkout}/exe/sigfactory check 2>&1"], &:read)
    lines = said.lines.grep(/desk\.rb:14:/)
    puts "#{ran == "raises" && lines.empty? ? "MISSED" : "right "}  #{ran}, #{lines.empty? ? "nothing said" : lines.first.strip[0, 130]}  #{name}"
    puts said if ENV["ALL"]
  end
end
