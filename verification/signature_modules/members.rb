# frozen_string_literal: true

# A module that the app's own signature files alone name is left alone where
# the class it is mixed into has every method it declares. Each class here
# lacks `mass`, or has it otherwise than the module says, and the module says
# so in one of the forms RBS has. Ruby says what the class answers; a module
# that the check says nothing of is a MISS.
#
#   SIGFACTORY=<checkout> ruby verification/signature_modules/members.rb APP
#
# APP is a copy of the fixture shop with its database.
require "open3"
FORMS = {
  # name => [what the module holds, the class body in Ruby, how it is mixed in, what goes around]
  "right" => ["def mass: () -> Integer", "def mass = 1", nil, nil],
  "a method" => ["def mass: () -> Integer", "", nil, nil],
  "an interface" => ["include _Mass", "", nil, nil],
  "an alias" => ["alias mass weight", "", nil, nil],
  "an attr_reader" => ["attr_reader mass: Integer", "", nil, nil],
  "an attr_accessor, half there" => ["attr_accessor mass: Integer", "def mass = 1", nil, nil],
  "an attr_writer" => ["attr_writer mass: Integer", "", nil, nil],
  "a private method" => ["private def mass: () -> Integer", "", nil, nil],
  "a module_function" => ["def self?.mass: () -> Integer", "", nil, nil],
  "a library's module" => ["include Comparable", "", nil, nil],
  "a module of the signatures in between" => ["include CLASS::Inner", "", nil, "module Inner\n    include _Mass\n  end"],
  "a module of the signatures in between, a method" => ["include CLASS::Inner", "", nil, "module Inner\n    def mass: () -> Integer\n  end"],
  "a type of self" => [["_Mass", "def size: () -> Integer"], "def size = 1", nil, nil],
  "extended" => ["def mass: () -> Integer", "", "extend", nil],
  "extended, an interface" => ["include _Mass", "", "extend", nil],
  "prepended" => ["include _Mass", "", "prepend", nil],
  "written twice" => ["def weight: () -> Integer", "", nil, "module Reading\n    include _Mass\n  end"],
  "private in the class" => ["def mass: () -> Integer", "private def mass = 1", nil, nil],
  "another shape in the class" => ["def mass: () -> Integer", "def mass(kind) = kind", nil, nil],
  "undefined in the class" => ["def to_s: () -> String", "undef to_s", nil, nil]
}.freeze
app = File.expand_path(ARGV.fetch(0))
tree = ENV.fetch("SIGFACTORY")
names = FORMS.keys.each_with_index.to_h { |name, i| ["Crate#{(65 + i).chr}", name] }
code = names.map { |crate, name| "class #{crate}\n  def weight = 1\n  #{FORMS.fetch(name)[1]}\nend\n" }
sig = names.map do |crate, name|
  held, _, how, around = FORMS.fetch(name)
  self_type, held = held if held.is_a?(Array)
  "class #{crate}\n  def weight: () -> Integer\n  module Reading#{" : #{self_type}" if self_type}\n    def weight: () -> Integer\n    #{held.gsub("CLASS", crate)}\n  end\n  #{around}\n  #{how || "include"} #{crate}::Reading\nend\n".sub(name == "written twice" ? "    def weight: () -> Integer\n" : /\z\z/, "")
end
names.keys.zip(code) { |crate, text| File.write(File.join(app, "app/models/#{crate.gsub(/([a-z])([A-Z])/, "\\1_\\2").downcase}.rb"), text) }
File.write(File.join(app, "sig/crates.rbs"), "interface _Mass\n  def mass: () -> Integer\nend\n#{sig.join}")
run = ->(*args) { Open3.capture3({ "BUNDLE_GEMFILE" => "#{tree}/Gemfile", "SIGFACTORY_CHECKER" => ENV.fetch("CHECKER", "scarp") }, "bundle", "exec", "ruby", "-I#{tree}/lib", "#{tree}/exe/sigfactory", *args, chdir: app) }
_, err, = run.call("rbs")
out, more, = run.call("check", "--no-baseline")
lines = File.readlines(File.join(app, "sig/crates.rbs"))
said = out.lines.filter_map do |line|
  at = line[/\Asig\/crates\.rbs:(\d+)/, 1]&.to_i
  crate = at ? lines.first(at).reverse.filter_map { _1[/\Aclass (\w+)/, 1] }.first : line[/\bCrate[A-Z]\b/]
  crate && [crate, line.sub(/\A\S+ /, "").strip]
end.group_by(&:first)
warn err.lines.last(3), more.lines.last(3) if said.empty?
names.each { |crate, name| puts format("%-6s %-50s %s", said.key?(crate) ? "said" : (name == "right" ? "quiet" : "MISS"), name, said.fetch(crate, []).map(&:last).join(" / ")[0, 210]) }
