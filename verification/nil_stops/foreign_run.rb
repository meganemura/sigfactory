# frozen_string_literal: true

# Texts where `Lib::Runner.new("a")` builds an object of the app's class Mine: MISSED where ForeignClasses of CHECKOUT takes it for a library's.
#
#   CHECKOUT=<sigfactory> BUNDLE_GEMFILE=<a bundle with activesupport> bundle exec ruby foreign_run.rb
require "open3"
$LOAD_PATH.unshift "#{ENV.fetch("CHECKOUT")}/lib"
require "sigfactory"
require "sigfactory/names/foreign_classes"
LIB = "module Lib\n  def self.keep(name, klass) = const_set(name, klass)\nend\n"
MINE = "class Mine\n  def initialize(x) = puts(\"BUILT\")\nend\n"
CALL = "Lib::Runner.new(\"a\")\n"
{
  "control: a constant" => "Lib::Runner = Mine\n",
  "multiple write" => "Lib::Runner, x = Mine, 1\n",
  "||=" => "Lib::Runner ||= Mine\n",
  "const_set by send" => "Lib.send(:const_set, :Runner, Mine)\n",
  "const_set by a constant's name" => "N = :Runner\nLib.const_set(N, Mine)\n",
  "const_set by method" => "Lib.method(:const_set).call(:Runner, Mine)\n",
  "const_set by a block pass" => "{ Runner: Mine }.each(&Lib.method(:const_set))\n",
  "a library's helper with const_set" => "Lib.keep(:Runner, Mine)\n",
  "a library's helper with const_set, a string" => "Lib.keep(\"Runner\", Mine)\n",
  "deprecate_constant of Active Support" => "require \"active_support\"\nrequire \"active_support/deprecation\"\nmodule Lib\n  include ActiveSupport::Deprecation::DeprecatedConstantAccessor\n  deprecate_constant \"Runner\", \"::Mine\", deprecator: ActiveSupport::Deprecation.new(\"1\", \"a\").tap { _1.silenced = true }\nend\n",
  "eval" => "eval(\"Lib::Runner = Mine\")\n",
  "module_eval" => "Lib.module_eval(<<~X)\n  Runner = Mine\nX\n",
  "const_added" => "module Lib\n  autoload(:Runner, \"./nothing\")\n  const_set(:Runner, Mine)\nend\n",
  "a namespace's own name" => "Lib::Runner = Class.new(Mine)\n",
  "new of the library's class changed" => "class Lib::Tool\nend\nLib::Tool.singleton_class.define_method(:new) { |*a| Mine.new(*a) }\n",
  "Struct's constant" => "Struct.new(\"Runner\", :x) { def initialize(x) = puts(\"BUILT\") }\nLib::Runner = Struct::Runner\n"
}.each do |name, text|
  call = name.start_with?("new of") ? "Lib::Tool.new(\"a\")\n" : name.start_with?("Struct") ? "Struct::Runner.new(\"a\")\n" : CALL
  text = text.sub("Lib::Runner = Struct::Runner\n", "")
  out, = Open3.capture2e("ruby", "-W0", "-e", "module Lib\n  class Tool\n  end\nend\n#{LIB}#{MINE}#{text}#{call}")
  found = Sigfactory::ForeignClasses.new([MINE, text, call], ["Mine"]).calls(call)
  puts "#{(out.include?("BUILT") ? (found.empty? ? "held" : "MISSED") : "NOT RUN #{out[0, 120]}").ljust(8)} #{name}"
end
