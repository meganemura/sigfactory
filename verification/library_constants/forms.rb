# frozen_string_literal: true

# What a method of a library gives that reads a constant, asked of the reader of bodies and of Ruby. Each form is a small library in a process of its own.
#   cd <sigfactory> && bundle exec ruby -Itest -Ilib <this file>
require "test_helper"
require "open3"
load File.expand_path("test/reading_test.rb")

one = ->(body, more = "") { ["module Shop\n#{body}\nend\n#{more}", "Shop", true, :one, "Shop.one"] }
kid = ->(body, more = "") { ["module Shop\n#{body}\nend\n#{more}", "Shop::Kid", false, :one, "Shop::Kid.new.one"] }
FORMS = {
  "right" => one.("  ONE = 1\n  def self.one = ONE"),
  "a private constant nearer" => kid.("  ONE = 1\n  class Kid\n    ONE = \"a\"\n    private_constant :ONE\n    def one = ONE\n  end"),
  "a private class nearer" => kid.("  class One\n    def self.zt = 1\n  end\n  class Kid\n    class One\n      def self.zt = \"a\"\n    end\n    private_constant :One\n    def one = One.zt\n  end"),
  "a private constant above" => kid.("  ONE = 1\n  class Base\n    ONE = \"a\"\n    private_constant :ONE\n  end\n  class Kid < Base\n    def one = ONE\n  end", "ONE = 1\n"),
  "private by send" => kid.("  ONE = 1\n  class Kid\n    ONE = \"a\"\n    send(:private_constant, \"ONE\")\n    def one = ONE\n  end"),
  "private by a list" => kid.("  ONE = 1\n  class Kid\n    ONE = \"a\"\n    private_constant(*%i[\n      ONE\n    ])\n    def one = ONE\n  end"),
  "private from outside" => kid.("  ONE = 1\n  class Kid\n    ONE = \"a\"\n    def one = ONE\n  end\n  Kid.private_constant :ONE"),
  "private, all of them" => kid.("  ONE = 1\n  class Kid\n    ONE = \"a\"\n    private_constant(*constants)\n    def one = ONE\n  end"),
  "private, all of them, by each" => kid.("  ONE = 1\n  class Kid\n    ONE = \"a\"\n    constants.each { |name| private_constant name }\n    def one = ONE\n  end"),
  "private by a helper" => kid.("  ONE = 1\n  def self.hide(owner, *names) = owner.private_constant(*names)\n  class Kid\n    ONE = \"a\"\n    def one = ONE\n  end\n  hide(Kid, :ONE)"),
  "private by a name in parts" => kid.("  ONE = 1\n  class Kid\n    ONE = \"a\"\n    private_constant \"O\#{\"NE\"}\"\n    def one = ONE\n  end"),
  "private by a text" => kid.("  ONE = 1\n  class Kid\n    ONE = \"a\"\n    class_eval(\"private_constant :ONE\")\n    def one = ONE\n  end"),
  "private by a method object" => kid.("  ONE = 1\n  class Kid\n    ONE = \"a\"\n    [:ONE].each(&method(:private_constant))\n    def one = ONE\n  end"),
  "private in a class with a name given later" => ["module Shop\n  ONE = 1\n  made = Class.new { const_set(:ONE, \"a\"); private_constant(*constants) }\n  const_set(:Kid, made)\n  class Kid\n    def one = ONE\n  end\nend\n", "Shop::Kid", false, :one, "Shop::Kid.new.one"],
  "a private constant above, one at the top" => kid.("  class Base\n    ONE = \"a\"\n    private_constant :ONE\n  end\n  class Kid < Base\n    def one = ONE\n  end", "ONE = 1\n"),
  "a constant of a module mixed in" => kid.("  module Mix\n    ONE = \"a\"\n  end\n  class Kid\n    include Mix\n    def one = ONE\n  end", "ONE = 1\n"),
  "a module mixed into the outer" => kid.("  module Mix\n    ONE = \"a\"\n  end\n  include Mix\n  class Kid\n    def one = ONE\n  end", "ONE = 1\n"),
  "a compact name" => ["module Shop\n  ONE = 1\n  class Kid; end\nend\nONE = \"a\"\nclass Shop::Kid\n  def one = ONE\nend\n", "Shop::Kid", false, :one, "Shop::Kid.new.one"],
  "in class << self" => one.("  ONE = 1\n  class << self\n    ONE = \"a\"\n    def one = ONE\n  end"),
  "in class << self, read" => one.("  ONE = 1\n  class << self\n    def one = ONE\n  end"),
  "self.class::" => kid.("  class Base\n    ONE = 1\n    def one = self.class::ONE\n  end\n  class Kid < Base\n    ONE = \"a\"\n  end"),
  "self::" => one.("  ONE = 1\n  def self.one = self::ONE"),
  "a class below writes its own" => kid.("  class Base\n    ONE = 1\n    def one = ONE\n  end\n  class Kid < Base\n    ONE = \"a\"\n  end"),
  "class_eval of a block" => kid.("  ONE = 1\n  class Kid\n    ONE = \"a\"\n  end\n  Kid.class_eval do\n    def one = ONE\n  end"),
  "class_eval of a text" => kid.("  ONE = 1\n  class Kid\n    ONE = \"a\"\n  end\n  Kid.class_eval \"def one = ONE\""),
  "define_method" => kid.("  ONE = 1\n  class Kid\n    ONE = \"a\"\n  end\n  Kid.define_method(:one) { ONE }"),
  "Class.new with a block" => kid.("  ONE = 1\n  Kid = Class.new do\n    self::ONE = \"a\"\n    def one = ONE\n  end"),
  "Struct.new with a block" => kid.("  ONE = 1\n  Kid = Struct.new(:zx) do\n    self::ONE = \"a\"\n    def one = ONE\n  end"),
  "const_missing" => one.("  def self.const_missing(name) = \"a\"\n  def self.one = Shop::ONE", "ONE = 1\n"),
  "written later by a method" => one.("  ONE = 1\n  def self.late = Shop.const_set(\"O\" + \"NE\", \"a\")\n  def self.one\n    late\n    ONE\n  end"),
  "written later by a text" => one.("  ONE = 1\n  def self.late = class_eval(\"remove_const(:O\" + \"NE); ONE = 'a'\")\n  def self.one\n    late\n    ONE\n  end"),
  "written later by eval" => one.("  ONE = 1\n  def self.late = eval(\"ONE = 'a'\")\n  def self.one\n    late\n    ONE\n  end"),
  "written later by eval, a name in parts" => one.("  ONE = 1\n  def self.late = eval(\"O\" + \"NE = 'a'\")\n  def self.one\n    late\n    ONE\n  end"),
  "a file that a method requires" => one.("  ONE = 1\n  def self.late = load(__FILE__.sub(\"library\", \"more\"))\n  def self.one\n    late\n    ONE\n  end"),
  "a number times a list" => one.("  ONE = [1] * \",\"\n  def self.one = ONE"),
  "a power below zero" => one.("  ONE = 10 ** -1\n  def self.one = ONE"),
  "a root of a negative" => one.("  ONE = (-2) ** 0.5\n  def self.one = ONE"),
  "a division of rationals" => one.("  ONE = 1 / 2r\n  def self.one = ONE"),
  "nil and" => one.("  ONE = nil & 1\n  def self.one = ONE"),
  "an append" => one.("  ONE = \"a\" << 98\n  def self.one = ONE"),
  "a string that is changed" => one.("  ONE = +\"a\"\n  def self.one = ONE"),
  "a list that is changed" => one.("  ONE = [1]\n  ONE << \"a\"\n  def self.one = ONE.last"),
  "a hash that is changed" => one.("  ONE = { a: 1 }\n  ONE[:a] = \"b\"\n  def self.one = ONE[:a]"),
  "a list, first" => one.("  ONE = [1, \"a\"].freeze\n  def self.one = ONE.last"),
  "a switch that is nil" => one.("  ONE = nil\n  def self.one = ONE ? \"a\" : 1"),
  "a switch that a load sets" => one.("  ONE = false\n  def self.late = load(__FILE__.sub(\"library\", \"more\"))\n  def self.one\n    late\n    ONE ? \"a\" : 1\n  end"),
  "an object with a method of its own" => one.("  ONE = \"a\"\n  def self.late = ONE.define_singleton_method(:size) { \"b\" }\n  def self.one\n    late\n    ONE.size\n  end"),
  "an alias of a class" => one.("  class Zc\n    def self.zt = 1\n  end\n  ONE = Zc\n  def self.one = ONE.zt"),
  "an alias of a class below" => one.("  class Zc\n    def self.zt = 1\n  end\n  class Zd < Zc\n    def self.zt = \"a\"\n  end\n  ONE = Zd\n  def self.one = ONE.zt"),
  "a times of the library" => one.("  ONE = 2 * 3\n  def self.one = ONE", "class Integer\n  alias ztimes *\n  def *(other) = \"a\"\nend\n"),
  "a deprecated constant" => one.("  ONE = 1\n  deprecate_constant :ONE\n  def self.one = ONE"),
  "a constant in a refinement" => one.("  ONE = 1\n  module Zr\n    refine(Integer) { def zz = ONE }\n  end\n  using Zr\n  def self.one = 1.zz"),
  "a line that runs twice" => one.("  2.times { |n| remove_const(:ONE) if n == 1; const_set(:ONE, n.zero? ? 1 : \"a\") }\n  def self.one = ONE"),
  "a block's own scope" => one.("  ONE = 1\n  Module.new { ONE = \"a\" } rescue 1\n  def self.one = ONE")
}
suite = ReadingTest.new("asked")
FORMS.each do |name, (library, owner, itself, method, code)|
  app = "class Cart\nend\n"
  said = begin
    dir = Dir.mktmpdir
    File.write("#{dir}/more.rb", "Shop.send(:remove_const, :O#{"NE"}) rescue 1\nmodule Shop\n  ONE = \"a\"\nend\n")
    suite.instance_variable_set(:@dir, dir)
    # An older head takes its library from the constant.
    ReadingTest.send(:remove_const, :LIBRARY)
    ReadingTest.const_set(:LIBRARY, library)
    reader = suite.reader(app_text: app)
    value = reader.result(owner, itself, method)
    suite.names(value)&.join(" | ") || "untyped (#{value.why})"
  rescue StandardError, Minitest::Assertion => e
    "#{e.class}: #{e.message.lines.first}"
  end
  real, = Open3.capture2e(RbConfig.ruby, "-W0", "-e", "load ARGV[0]; v = (#{code}); print(Module === v ? \"singleton(\#{v})\" : v.class)", "#{dir}/library.rb")
  FileUtils.remove_entry(dir)
  mark = said.start_with?("untyped") || said.split(" | ").include?(real.strip) || said == "Numeric" ? " " : "WRONG"
  puts "%-5s %-42s %-14s %s" % [mark, name, real.strip.lines.last.to_s[0, 60], said[0, 110]]
end
$stdout.flush
# The test file runs its own tests at the exit.
exit!
