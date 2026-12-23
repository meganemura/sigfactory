# frozen_string_literal: true

# How a library may reach a class method of the app by a name that one of its
# files writes and another one sends. Each case is the texts of two library
# files, A and B, and Ruby is the judge: they are loaded in a process of
# their own beside the app's class, `Lib.run` gets an object of that class,
# and what `Page.load_rows` was passed is compared with what the reading of
# the libraries (Reflect.library_calls) says that it may be passed.
#
#   SIGFACTORY=<checkout> bundle exec ruby -W0 verification/named_prepends/library_names.rb
$LOAD_PATH.unshift("#{ENV.fetch("SIGFACTORY")}/lib")
require "prism"
require "set"
%w[closed_world redefined library_calls].each { require "sigfactory/#{_1}" }

APP = "class Page\n  SEEN = []\n  def self.load_rows(rows, side = :last) = SEEN << side\nend\n"
send = ->(name) { "module Lib\n  def self.run(x) = x.class.public_send(#{name}, [], :other)\nend\n" }
lib = ->(body) { "module Lib\n#{body.gsub(/^(?=.)/, "  ")}\nend\n" }
CASES = {
  "control, one file" => ["", send.(":load_rows")],
  "control, nothing" => ["", "module Lib\n  def self.run(x) = x\nend\n"],
  # A constant.
  "a constant" => [lib.("NAME = :load_rows"), send.("NAME")],
  "a frozen text" => [lib.("NAME = \"load_rows\".freeze"), send.("NAME")],
  "a text made a symbol there" => [lib.("NAME = \"load_rows\""), send.("NAME.to_sym")],
  "a condition" => [lib.("NAME = RUBY_VERSION > \"1\" ? :load_rows : :size"), send.("NAME")],
  "a begin" => [lib.("NAME = begin\n  1\n  :load_rows\nend"), send.("NAME")],
  "a case" => [lib.("NAME = case 1 when 1 then :load_rows else :size end"), send.("NAME")],
  "or" => [lib.("NAME = ENV[\"NONE\"] || :load_rows"), send.("NAME")],
  "a hash" => [lib.("VIA = { rows: :load_rows }.freeze"), send.("VIA[:rows]")],
  "a hash by fetch" => [lib.("VIA = { rows: :load_rows }.freeze"), send.("VIA.fetch(:rows)")],
  "a hash turned round" => [lib.("VIA = { load_rows: 1 }.freeze"), send.("VIA.invert[1]")],
  "a hash's label" => [lib.("VIA = { load_rows: 1 }.freeze"), send.("VIA.keys.first")],
  "a hash's pairs" => [lib.("VIA = { load_rows: 1 }.freeze"), lib.("def self.run(x) = VIA.each { |name, _| x.class.public_send(name, [], :other) }")],
  "a list's pattern" => [lib.("NAMES = %i[load_rows].freeze"), lib.("def self.run(x)\n  NAMES => [name]\n  x.class.public_send(name, [], :other)\nend")],
  "a list's case in" => [lib.("NAMES = %i[load_rows].freeze"), lib.("def self.run(x)\n  case NAMES\n  in [name] then x.class.public_send(name, [], :other)\n  end\nend")],
  "a hash's pattern" => [lib.("VIA = { via: :load_rows }.freeze"), lib.("def self.run(x)\n  VIA => { via: }\n  x.class.public_send(via, [], :other)\nend")],
  "a list, first" => [lib.("NAMES = %w[load_rows].freeze"), lib.("def self.run(x)\n  name, = NAMES\n  x.class.public_send(name, [], :other)\nend")],
  "a list in a for" => [lib.("NAMES = %w[load_rows].freeze"), lib.("def self.run(x)\n  for name in NAMES do x.class.public_send(name, [], :other) end\nend")],
  "a list, it" => [lib.("NAMES = %w[load_rows].freeze"), lib.("def self.run(x) = NAMES.each { x.class.public_send(it, [], :other) }")],
  "a list, a method object" => [lib.("NAMES = %w[load_rows].freeze"), lib.("def self.run(x) = NAMES.each_with_object(:other).each { |name, side| x.class.method(name).call([], side) }")],
  "all arguments in a list" => [lib.("CALL = [:load_rows, [], :other].freeze"), lib.("def self.run(x) = x.class.public_send(*CALL)")],
  "a list that grows" => [lib.("NAMES = []\nNAMES << :load_rows"), send.("NAMES.last")],
  "a list that grows by a method" => [lib.("NAMES = []\ndef self.add = NAMES.push(:load_rows)\nadd"), send.("NAMES.last")],
  "a list that grows through a local" => [lib.("NAMES = []\nall = NAMES\nall << :load_rows"), send.("NAMES.last")],
  "a list that grows in a tap" => [lib.("NAMES = [].tap { |all| all << :load_rows }"), send.("NAMES.last")],
  "a hash that grows by a default" => [lib.("VIA = Hash.new { |all, key| all[key] = :load_rows }"), send.("VIA[:rows]")],
  "a hash that grows by to_h" => [lib.("VIA = %w[load_rows].to_h { |name| [name.size, name] }"), send.("VIA[9]")],
  "a hash by a merge" => [lib.("VIA = {}\nMORE = VIA.merge(rows: :load_rows)"), send.("MORE[:rows]")],
  "a constant of a constant" => [lib.("FIRST = :load_rows\nNAME = FIRST"), send.("NAME")],
  "a constant by its path" => ["module Lib; end\nLib::NAME = :load_rows\n", send.("NAME")],
  "two constants" => [lib.("NAME, OTHER = :load_rows, 1"), send.("NAME")],
  "const_set" => [lib.("const_set(:NAME, :load_rows)"), send.("NAME")],
  "const_set, computed" => [lib.("const_set([\"NA\", \"ME\"].join, :load_rows)"), send.("NAME")],
  "const_get" => [lib.("NAME = :load_rows"), send.("const_get(:NAME)")],
  "const_get, computed" => [lib.("NAME = :load_rows"), send.("const_get([\"NA\", \"ME\"].join)")],
  "constants, each" => [lib.("NAME = :load_rows"), lib.("def self.run(x) = constants.each { |name| x.class.public_send(const_get(name), [], :other) }")],
  "a Struct" => [lib.("ROWS = Struct.new(:via).new(:load_rows)"), send.("ROWS.via")],
  "a Struct of a list" => [lib.("ALL = [Struct.new(:via).new(:load_rows)].freeze"), lib.("def self.run(x) = ALL.each { |one| x.class.public_send(one.via, [], :other) }")],
  "a Struct of a list, by first" => [lib.("ALL = [Struct.new(:via).new(:load_rows)].freeze"), send.("ALL.first.via")],
  "a lambda" => [lib.("NAME = -> { :load_rows }"), send.("NAME.call")],
  "a proc in a hash" => [lib.("VIA = { rows: proc { :load_rows } }"), send.("VIA[:rows].call")],
  "a lambda in a hash" => [lib.("VIA = { rows: -> { :load_rows } }"), send.("VIA[:rows].call")],
  "a lambda that sends" => [lib.("RUN = ->(x, name) { x.class.public_send(name, [], :other) }"), lib.("def self.run(x) = RUN.call(x, :load_rows)")],
  "const_missing" => [lib.("def self.const_missing(_) = :load_rows"), send.("Lib::NAME")],
  "a class's name" => [lib.("class LoadRows; end"), send.("LoadRows.name.split(\"::\").last.gsub(/(?<=.)[A-Z]/) { \"_\#{_1}\" }.downcase")],
  # A global, a class variable, an instance variable of the module.
  "a global" => ["$via = :load_rows\n", send.("$via")],
  "a global under another name" => ["$via = :load_rows\nalias $by $via\n", send.("$by")],
  "a class variable" => ["class Kit\n  @@via = :load_rows\nend\n", "class Kit\n  def self.run(x) = x.class.public_send(@@via, [], :other)\nend\nLib = Kit\n"],
  "a class variable, set" => ["class Kit\n  class_variable_set(:@@via, :load_rows)\nend\n", "class Kit\n  def self.run(x) = x.class.public_send(@@via, [], :other)\nend\nLib = Kit\n"],
  "a class variable, got" => ["class Kit\n  @@via = :load_rows\nend\n", "class Kit\n  def self.run(x) = x.class.public_send(class_variable_get(:@@via), [], :other)\nend\nLib = Kit\n"],
  "an instance variable of the module" => [lib.("@via = :load_rows"), send.("@via")],
  "an instance variable of a class's objects" => ["class Kit\n  def initialize = @via = :load_rows\nend\n", "class Kit\n  def run(x) = x.class.public_send(@via, [], :other)\n  def self.run(x) = new.run(x)\nend\nLib = Kit\n"],
  "an instance variable of a class above" => ["class Base\n  def initialize = @via = :load_rows\nend\n", "class Kit < Base\n  def run(x) = x.class.public_send(@via, [], :other)\n  def self.run(x) = new.run(x)\nend\nLib = Kit\n"],
  "an instance variable, got" => [lib.("@via = :load_rows"), send.("instance_variable_get(:@via)")],
  "a thread's variable" => ["Thread.current[:via] = :load_rows\n", send.("Thread.current[:via]")],
  "an ENV" => ["ENV[\"VIA\"] = \"load_rows\"\n", send.("ENV[\"VIA\"]")],
  "an ENV by fetch" => ["ENV[\"VIA\"] = \"load_rows\"\n", send.("ENV.fetch(\"VIA\")")],
  # What a method gives.
  "a method of a module" => [lib.("def self.via = :load_rows"), send.("Lib.via")],
  "a method of the same module" => [lib.("def self.via = :load_rows"), send.("via")],
  "a method of the same module, self" => [lib.("def self.via = :load_rows"), send.("self.via")],
  "a method of the class above" => ["class Base\n  def via = :load_rows\nend\n", "class Kit < Base\n  def run(x) = x.class.public_send(via, [], :other)\n  def self.run(x) = new.run(x)\nend\nLib = Kit\n"],
  "a class's method that a class below gives" => ["class Base\n  def self.run(x) = x.class.public_send(via, [], :other)\nend\n", "class Kit < Base\n  def self.via = :load_rows\nend\nLib = Kit\n"],
  "a method of an object" => ["class Kit\n  def via = :load_rows\nend\n", send.("Kit.new.via")],
  "a method, in a local" => [lib.("def self.via = :load_rows"), lib.("def self.run(x)\n  name = Lib.via\n  x.class.public_send(name, [], :other)\nend")],
  "a method, by &" => [lib.("def self.via = :load_rows"), lib.("def self.run(x) = [x.class].each(&Lib.via) rescue x.class.load_rows([], :last)")],
  "a class attribute" => ["class Kit\n  class << self; attr_accessor :via; end\n  self.via = :load_rows\nend\n", send.("Kit.via")],
  "a class attribute, self" => ["class Kit\n  class << self; attr_accessor :via; end\n  self.via = :load_rows\nend\n", "class Kit\n  def self.run(x) = x.class.public_send(via, [], :other)\nend\nLib = Kit\n"],
  "a configuration" => ["Config = Struct.new(:via).new\nConfig.via = :load_rows\n", send.("Config.via")],
  "a configuration in a module" => [lib.("Settings = Struct.new(:via)\ndef self.config = @config ||= Settings.new(:load_rows)"), send.("Lib.config.via")],
  # An argument.
  "an argument" => [lib.("def self.by(x, name) = x.class.public_send(name, [], :other)"), lib.("def self.run(x) = by(x, :load_rows)")],
  "an argument with its own" => [lib.("def self.by(x, name, *more) = x.class.public_send(name, *more)"), lib.("def self.run(x) = by(x, :load_rows, [], :other)")],
  "an argument, forwarded" => [lib.("def self.by(x, ...) = x.class.public_send(...)"), lib.("def self.run(x) = by(x, :load_rows, [], :other)")],
  "a keyword" => [lib.("def self.by(x, via:) = x.class.public_send(via, [], :other)"), lib.("def self.run(x) = by(x, via: :load_rows)")],
  "a default" => [lib.("NAME = :load_rows"), lib.("def self.run(x, via = NAME) = x.class.public_send(via, [], :other)")],
  "a macro" => ["class Kit\n  def self.via(name) = @via = name\n  def self.run(x) = x.class.public_send(@via, [], :other)\nend\n", "class Rows < Kit\n  via :load_rows\nend\nLib = Rows\n"],
  "a macro that writes a method" => ["class Kit\n  def self.hand(name) = define_singleton_method(:run) { |x| x.class.public_send(name, [], :other) }\nend\n", "class Rows < Kit\n  hand :load_rows\nend\nLib = Rows\n"],
  "a send of the libraries' own" => ["class Module\n  def run_by(name, *more) = public_send(name, *more)\nend\n", lib.("def self.run(x) = x.class.run_by(:load_rows, [], :other)")],
  "a send under another name" => ["class Module\n  alias run_by public_send\nend\n", lib.("def self.run(x) = x.class.run_by(:load_rows, [], :other)")],
  # A name in parts.
  "a part in a text" => [lib.("KIND = \"rows\""), send.("\"load_\#{KIND}\"")],
  "a part before a text" => [lib.("KIND = \"load\""), send.("\"\#{KIND}_rows\"")],
  "a part added" => [lib.("KIND = \"load\""), send.("KIND + \"_rows\"")],
  "a part added, one file" => ["", send.("\"load\" + \"_rows\"")],
  "a part added to the first, one file" => ["", send.("\"load_\" + [\"rows\"].first")],
  "parts joined" => ["", send.("%w[load rows].join(\"_\")")],
  "a format" => ["", send.("format(\"load_%s\", \"rows\")")],
  "a suffix cut" => ["", send.("\"load_rows!\".delete_suffix(\"!\")")],
  "a part in a constant" => [lib.("KIND = \"rows\"\nNAME = \"load_\#{KIND}\""), send.("NAME")],
  # Code in a text.
  "a constant in a text" => [lib.("module_eval(\"NAME = :load_rows\")"), send.("NAME")],
  "a send in a text" => [lib.("NAME = :load_rows"), lib.("module_eval(\"def self.run(x) = x.class.public_send(NAME, [], :other)\")")],
  "a call in a text" => ["", lib.("module_eval(\"def self.run(x) = x.class.load_rows([], :other)\")")],
  "a call in a text of the other file" => [lib.("CODE = \"def self.run(x) = x.class.load_rows([], :other)\""), lib.("module_eval(CODE)")],
  "a call in ERB" => ["require \"erb\"\nCODE = \"<% x.class.load_rows([], :other) %>\"\n", lib.("def self.run(x) = ERB.new(CODE).result(binding)")]
}.freeze

NAMES = { "load_rows" => ["Page"] }.freeze
SELVES = Class.ancestors.filter_map { _1.name&.split("::")&.last }.to_set
def passed(texts)
  calls = Sigfactory::LibraryCalls
  sends = calls::SENDS | calls.renames(texts)
  values = Sigfactory::LibraryValues.of(texts, NAMES.keys)
  about = calls.about(values)
  texts.flat_map { |text| calls.in(text, NAMES, SELVES, sends, values, about).fetch("load_rows", []) }
end

def ran(texts)
  reader, writer = IO.pipe
  pid = fork do
    $stderr.reopen(File::NULL)
    [APP, *texts].each_with_index { |text, i| eval(text, TOPLEVEL_BINDING, "f#{i}.rb") }
    begin
      Lib.run(Page.new)
    rescue StandardError => e
      Page::SEEN << "raised #{e.class} #{e.message}"[0, 90]
    end
    writer << Marshal.dump(Page::SEEN)
    writer.close
    exit!(0)
  end
  writer.close
  Process.wait(pid)
  text = reader.read
  text.empty? ? ["died"] : Marshal.load(text)
end

rows = CASES.select { |name, _| ARGV.empty? || ARGV.include?(name) }.map do |name, texts|
  sides = ran(texts)
  found = passed(texts)
  lost = sides.reject { |side| found.any? { _1.nil? || _1[1].nil? || _1[1] == side.to_s } }
  verdict = sides.any? { _1.to_s.start_with?("raised", "died") } ? "broken" : sides.empty? ? (found.empty? ? "quiet" : "extra") : lost.empty? ? "seen" : "MISS"
  puts format("%-7s %-45s %s", verdict, name, verdict == "seen" ? "" : "#{sides.inspect} #{found.inspect}")
  verdict
end
puts rows.tally.map { |k, v| "#{k} #{v}" }.join(", ")
