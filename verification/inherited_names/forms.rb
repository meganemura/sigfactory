# frozen_string_literal: true

# Classes whose superclass or mixin is a name that two places may hold, one
# of which answers every name. `N.new.total` and `N.total` run where the one
# Ruby means has the method_missing, and raise elsewhere. "HIDDEN" is an error
# that sigfactory does not report, "false" a call that works and is reported.
#
#   SIGFACTORY=<checkout> ruby forms.rb FOLDER     FOLDER is new
require "fileutils"
require "open3"

ANSWERS = "def method_missing(*) = 5\n def respond_to_missing?(*) = true"
OUTER = "module Say\n #{ANSWERS}\nend"
HOLD = "module Say\n end"
# Name => the text, inside a module of its own; the class asked is Row.
FORMS = {
  "the outer one" => "#{OUTER}\nclass Row\n include Say\nend",
  "the superclass holds one" => "#{OUTER}\nclass Up\n #{HOLD}\nend\nclass Row < Up\n include Say\nend",
  "a mixin above holds one" => "#{OUTER}\nmodule Mix\n #{HOLD}\nend\nclass Row\n include Mix\n include Say\nend",
  "a prepended one holds one" => "#{OUTER}\nmodule Front\n #{HOLD}\nend\nclass Row\n prepend Front\n include Say\nend",
  "a prepended one of the superclass" => "#{OUTER}\nmodule Front\n #{HOLD}\nend\nclass Up\n prepend Front\nend\nclass Row < Up\n include Say\nend",
  "prepended in one line" => "#{OUTER}\nmodule Front\n #{HOLD}\nend\nclass Row\n include Say, Front\nend",
  "included from outside" => "#{OUTER}\nmodule Mix\n #{HOLD}\nend\nclass Row\nend\nRow.include(Mix)\nclass Row\n include Say\nend",
  "included in class_eval" => "#{OUTER}\nmodule Mix\n #{HOLD}\nend\nclass Row\nend\nRow.class_eval { include Mix }\nclass Row\n include Say\nend",
  "sent include" => "#{OUTER}\nmodule Mix\n #{HOLD}\nend\nclass Row\n send(:include, Mix)\n include Say\nend",
  "a mixin by a constant" => "#{OUTER}\nmodule Mix\n #{HOLD}\nend\nOther = Mix\nclass Row\n include Other\n include Say\nend",
  "a superclass by a constant" => "#{OUTER}\nclass Up\n #{HOLD}\nend\nOther = Up\nclass Row < Other\n include Say\nend",
  "a superclass made by Class.new" => "#{OUTER}\nUp = Class.new do\n const_set(:Say, Module.new)\nend\nclass Row < Up\n include Say\nend",
  "a superclass that is a Struct" => "#{OUTER}\nUp = Struct.new(:a) do\n const_set(:Say, Module.new)\nend\nclass Row < Up\n include Say\nend",
  "const_set on the superclass" => "#{OUTER}\nclass Up\n const_set(:Say, Module.new)\nend\nclass Row < Up\n include Say\nend",
  "a constant of the superclass" => "#{OUTER}\nmodule Quiet\nend\nclass Up\n Say = Quiet\nend\nclass Row < Up\n include Say\nend",
  "Module.new in the superclass" => "#{OUTER}\nclass Up\n Say = Module.new\nend\nclass Row < Up\n include Say\nend",
  "a constant in one assignment" => "#{OUTER}\nmodule Quiet\nend\nclass Up\n Say, Two = Quiet, 2\nend\nclass Row < Up\n include Say\nend",
  "an or-assigned constant" => "#{OUTER}\nmodule Quiet\nend\nclass Up\n Say ||= Quiet\nend\nclass Row < Up\n include Say\nend",
  "written on the class" => "#{OUTER}\nmodule Quiet\nend\nclass Up\nend\nUp::Say = Quiet\nclass Row < Up\n include Say\nend",
  "a module by its path" => "#{OUTER}\nclass Up\nend\nmodule Up::Say\nend\nclass Row < Up\n include Say\nend",
  "in the class's own singleton" => "#{OUTER}\nclass Row\n class << self\n  #{HOLD}\n  include Say\n end\nend",
  "extended by the singleton" => "#{OUTER}\nclass Row\n class << self\n  include Say\n end\nend",
  "extended, one in the class" => "#{OUTER}\nclass Row\n #{HOLD}\n class << self\n  include Say\n end\nend",
  "a loop over mixins" => "#{OUTER}\nclass Up\n #{HOLD}\nend\nclass Row < Up\n [Say].each { |one| include one }\nend",
  "by const_get" => "#{OUTER}\nclass Up\n #{HOLD}\nend\nclass Row < Up\n include const_get(:Say)\nend",
  "the superclass by a name in it" => "class Say\n #{ANSWERS}\nend\nclass Up\n class Say\n end\n class Row < Say\n end\nend\nRow = Up::Row",
  "a superclass in the nesting's superclass" => "class Say\n #{ANSWERS}\nend\nclass Up\n class Say\n end\nend\nclass Low < Up\n class Row < Say\n end\nend",
  "the same, asked by its own name" => "class Say\n #{ANSWERS}\nend\nclass Up\n class Say\n end\nend\nclass Low < Up\n class Deep < Say\n end\nend\nRow = Low::Deep",
  "reopened after" => "#{OUTER}\nclass Up\nend\nclass Row < Up\n include Say\nend\nclass Up\n #{HOLD}\nend",
  "in a concern's included block" => "#{OUTER}\nmodule Mix\n #{HOLD}\n def self.included(base) = base.include(Say)\nend\nclass Row\n include Mix\nend",
  "Data" => "#{OUTER}\nclass Row < Data.define(:a)\n include Say\n def self.new = super(a: 1)\nend",
  "undefined below" => "#{OUTER}\nclass Row\n include Say\n undef_method :method_missing\nend",
  "answered only for some" => "module Say\n def method_missing(name, *) = name == :odd ? 5 : super\nend\nclass Row\n include Say\nend",
  "a method_missing by a macro" => "class Row\n define_method(:method_missing) { |*| 5 }\nend",
  "a method_missing by an alias" => "class Row\n def any(*) = 5\n alias method_missing any\nend",
  "delegate_missing in the superclass" => "class Up\n #{ANSWERS}\nend\nclass Row < Up\nend",
  "remove_const" => "#{OUTER}\nclass Up\n #{HOLD}\n remove_const(:Say)\nend\nclass Row < Up\n include Say\nend",
  "private_constant" => "#{OUTER}\nclass Up\n #{HOLD}\n private_constant :Say\nend\nclass Row < Up\n include Say\nend"
}.freeze

folder = File.expand_path(ARGV.fetch(0))
raise "#{folder} is there" if File.exist?(folder)

FileUtils.mkdir_p([File.join(folder, "lib"), File.join(folder, "config")])
File.write(File.join(folder, "Steepfile"), "target :lib do\n  check \"lib\"\n  signature \"sig\"\nend\n")
File.write(File.join(folder, "forms.gemspec"), "Gem::Specification.new { |s| s.name = \"forms\"; s.version = \"0\"; s.summary = \"a\"; s.authors = [\"a\"] }\n")
wanted = {}
asks = +""
FORMS.each_with_index do |(name, text), at|
  # Each form at the top level, with every name of its own, since a wrapping
  # module is one more place to look a name up in.
  text = text.gsub(/\b(Say|Up|Row|Mix|Front|Other|Low|Quiet|Deep)\b/) { "#{_1}#{at}" }
  row = text.include?("class Low#{at}") && !text.include?("Row#{at} =") ? "Low#{at}::Row#{at}" : "Row#{at}"
  row = "Low#{at}::Deep#{at}" if text.include?("Deep#{at}")
  row = "Up#{at}::Row#{at}" if text.include?("Row#{at} = Up#{at}::Row#{at}")
  File.write(File.join(folder, "lib/form#{at}.rb"), "#{text.sub(/^Row\d+ = .*\n?\z/, "")}\n")
  [["#{row}.new.total", :object], ["#{row}.total", :class]].each do |code, side|
    asks << "  def self.ask#{at}_#{side} = #{code}\n"
    wanted[asks.lines.size + 1] = [name, side, at]
  end
end
File.write(File.join(folder, "lib/zask.rb"), "class Zask\n#{asks}end\n")
runs = wanted.to_h do |line, (_, side, at)|
  out, = Open3.capture2e("ruby", "-W0", "-e", "require 'set'; load ARGV[0]; load ARGV[1]; begin; Zask.ask#{at}_#{side}; print :runs; rescue NoMethodError; print :raises; end", File.join(folder, "lib/form#{at}.rb"), File.join(folder, "lib/zask.rb"))
  [line, out]
end
tree = ENV.fetch("SIGFACTORY")
%w[rbs check].each do |command|
  @out, = Open3.capture2e({ "BUNDLE_GEMFILE" => "#{tree}/Gemfile" }, "bundle", "exec", "ruby", "-W0", "-I#{tree}/lib", "#{tree}/exe/sigfactory", command, *(["--no-baseline"] if command == "check"), chdir: folder)
end
reported = @out.scan(/^lib\/zask\.rb:(\d+):/).flatten.map(&:to_i)
counts = Hash.new(0)
wanted.each do |line, (name, side, _)|
  verdict = { ["runs", true] => "false", ["raises", false] => "HIDDEN", ["runs", false] => "right", ["raises", true] => "right" }.fetch([runs[line], reported.include?(line)], "?")
  counts[verdict] += 1
  puts format("%-6s %-42s %-6s Ruby %s", verdict, name, side, runs[line][0, 60]) unless verdict == "right"
end
p counts
