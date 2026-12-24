# frozen_string_literal: true

# Writes one booted shop a form into s/, for bin/probe, for the rules that
# need the booted app: what every value gives by a name on a method with no
# type, a sentence that is no code, the methods of Process, a macro's writer,
# and a module of an initializer.
#   ruby shops.rb && bin/probe --checker scarp s
GO = ->(body) { { "app/models/go.rb" => "class Go\n  def get = #{body}\nend\n" } }
CRATE = ->(body) { { "app/models/crate.rb" => "class Crate\n  #{body}\nend\n" } }
MOD = { "app/models/tipping.rb" => "module Tipping\n  def get(flag = false) = flag ? \"a\" : raise(\"x\")\nend\n", "app/models/own.rb" => "class Own\n  include Tipping\nend\n" }
SPAWN = GO.("Process.spawn(\"true\")")
EXTRA = { "config/initializers/extra.rb" => "module Extra\n  def self.tip = \"a\"\nend\n" }
# name => [files, target, expression]
FORMS = {
  "every_control" => [{ **CRATE.("def present? = !@kept.nil?"), **GO.("Crate.new.present?") }, "Go#get", "Go.new.get"],
  "every_needs_one" => [{ **CRATE.("def present?(by) = by.to_s"), **GO.("Crate.new.present?(1)") }, "Go#get", "Go.new.get"],
  "every_needs_key" => [{ **CRATE.("def blank?(by:) = by.to_s"), **GO.("Crate.new.blank?(by: 1)") }, "Go#get", "Go.new.get"],
  "every_two" => [{ **CRATE.("def ==(other, by) = by.to_s"), **GO.("Crate.new.==(1, 2)") }, "Go#get", "Go.new.get"],
  "every_optional" => [{ **CRATE.("def present?(by = nil) = by ? by.to_s : true"), **GO.("Crate.new.present?(1)") }, "Go#get", "Go.new.get"],
  "every_block" => [{ **CRATE.("def present? = block_given? ? yield : true"), **GO.("Crate.new.present? { 5 }") }, "Go#get", "Go.new.get"],
  "every_class" => [{ **CRATE.("def self.nil?(by) = by.to_s"), **GO.("Crate.nil?(1)") }, "Go#get", "Go.new.get"],
  "every_untyped_one" => [{ **CRATE.("def self.pick(name) = public_send(name)\n  def present?(by) = JSON.parse(by)"), **GO.("Crate.new.present?(\"[1]\")") }, "Go#get", "Go.new.get"],
  "every_untyped_block" => [{ **CRATE.("def present?(&by) = by ? JSON.parse(by.call) : true"), **GO.("Crate.new.present? { \"[1]\" }") }, "Go#get", "Go.new.get"],
  "sentence_control" => [{ **MOD, "lib/late.rb" => "class Late\n  TEXT = \"sorts 2 orders and does include them\"\nend\n" }, "Tipping#get", "Own.new.get(true)"],
  "sentence_line" => [{ **MOD, "lib/late.rb" => "class Late\n  TEXT = \"sorts 2 orders and does this:\\nThread.include(Tipping)\"\n  def self.call\n    File.write(\"/tmp/v3rs_late.rb\", TEXT.lines.last)\n    require \"/tmp/v3rs_late.rb\"\n  end\nend\n" }, "Tipping#get", "(Late.call; Thread.new {}.tap(&:join).get)"],
  "process_control" => [SPAWN, "Go#get", "Go.new.get"],
  "process_def" => [{ **SPAWN, "config/initializers/p.rb" => "def Process.spawn(*) = \"b\"\n" }, "Go#get", "Go.new.get"],
  "process_late" => [{ **SPAWN, "lib/late.rb" => "class Late\n  def self.call = Process.define_singleton_method(:spawn) { |*| \"b\" }\nend\n" }, "Go#get", "(Late.call; Go.new.get)"],
  "process_prepend" => [{ **SPAWN, "config/initializers/p.rb" => "module Quiet\n  def spawn(*) = super.to_s\nend\nProcess.singleton_class.prepend(Quiet)\n" }, "Go#get", "Go.new.get"],
  "process_stub" => [{ **SPAWN, "test/go_test.rb" => "require_relative \"test_helper\"\nrequire \"minitest/mock\"\n\nclass GoTest < ActiveSupport::TestCase\n  def test_get\n    Process.stub(:spawn, \"b\") { assert_equal \"b\", Go.new.get }\n  end\nend\n" }, "Go#get", "Go.new.get"],
  "process_name" => [{ **SPAWN, "lib/late.rb" => "class Late\n  P = Process\n  def self.call = P.singleton_class.alias_method(:spawn, :clock_getres)\nend\n" }, "Go#get", "Go.new.get"],
  "process_exit" => [{ **GO.("Process.exit(1)"), "lib/late.rb" => "class Late\n  def self.call = Process.define_singleton_method(:exit) { |*| \"b\" }\nend\n" }, "Go#get", "(Late.call; Go.new.get)"],
  "writer_control" => [CRATE.("attr_writer :tip"), "Crate#tip=", "Crate.new.send(:tip=, 1)"],
  "writer_hook" => [{ **CRATE.("attr_writer :tip"), "lib/late.rb" => "class Crate\n  def tip=(given)\n    nil\n  end\nend\n" }, "Crate#tip=", "Crate.new.send(:tip=, 1)"],
  "writer_mixed" => [{ **CRATE.("attr_writer :tip"), "config/initializers/p.rb" => "module Quiet\n  def tip=(given)\n    super\n    nil\n  end\nend\nRails.application.config.to_prepare { Crate.prepend(Quiet) }\n" }, "Crate#tip=", "Crate.new.send(:tip=, 1)"],
  "writer_macro_later" => [{ **CRATE.("def self.late = attr_writer(:tip)\n  late\n  define_method(:\"\#{:tip}=\") { |given| nil }"), }, "Crate#tip=", "Crate.new.send(:tip=, 1)"],
  "extra_control" => [EXTRA, "Extra.tip", "Extra.tip"],
  "extra_twice" => [{ **EXTRA, "config/initializers/extra_two.rb" => "module Extra\n  def self.tip = 5\nend\n" }, "Extra.tip", "Extra.tip"],
  "extra_late" => [{ **EXTRA, "lib/late.rb" => "class Late\n  def self.call = Extra.define_singleton_method(:tip) { 5 }\nend\n" }, "Extra.tip", "(Late.call; Extra.tip)"],
  "extra_script" => [{ **EXTRA, "script/late.rb" => "module Extra\n  def self.tip = 5\nend\n" }, "Extra.tip", "(load(\"script/late.rb\"); Extra.tip)"]
}.freeze
INSERT = [["config/application.rb", "require_relative \"../vendor", "Dir[File.expand_path(\"../lib/*.rb\", __dir__)].each { require _1 }\n"]].freeze
Dir.mkdir("s") unless Dir.exist?("s")
FORMS.each do |name, (files, target, run)|
  write = { "config/sigfactory.rb" => "Sigfactory.infer_types = true\n", **files }
  File.write("s/#{name}_shop_cases.rb", "SHOP = #{{ "write" => write }.inspect}.freeze\nRUN = #{run.inspect}\nCASES = [[#{name.inspect}, nil, \":odd\", #{target.inspect}]].freeze\n")
end
