# `relation` written on a model by other ways than `def self.relation`.
a = eval(File.read(File.join(File.dirname(ENV.fetch("FORMS")), "forms.rb"))).to_h { [_1[0], _1] }
base = a.fetch("def self.relation")
file = base[1].keys.find { base[1][_1].include?("def self.relation") }
line = base[1][file][/^.*def self\.relation.*\n/]
to_a = base[1][file][/^.*def self\.to_a.*\n/].to_s
rest = "(*, **) = Zother.new(1, \"a\")"
form = ->(name, text, more = {}) { ["relation: #{name}", base[1].merge(file => base[1][file].sub(line) { text }.sub(to_a, "")).merge(more), base[2]] }
[form.("right", ""),
 form.("a class body", "  class << self\n    def relation#{rest}\n  end\n"),
 form.("private", "  def self.relation#{rest}\n  private_class_method :relation\n"),
 form.("a definer", "  define_singleton_method(:relation) { |*, **| Zother.new(1, \"a\") }\n"),
 form.("an extend", "  extend Zrel\n", { "app/models/zrel.rb" => "module Zrel\n  def relation#{rest}\nend\n" }),
 form.("a concern's class methods", "  include Zrel\n", { "app/models/concerns/zrel.rb" => "module Zrel\n  extend ActiveSupport::Concern\n  class_methods do\n    def relation#{rest}\n  end\nend\n" }),
 form.("in ApplicationRecord", "", { "app/models/application_record.rb" => "class ApplicationRecord < ActiveRecord::Base\n  primary_abstract_class\n  def self.relation#{rest}\nend\n" }),
 form.("one that calls super", "  def self.relation = super.extending(Module.new { def first(*) = Zother.new(1, \"a\")\n def count(*) = \"a\"\n def pluck(*) = [1] })\n"),
 form.("a delegate", "  class << self\n    delegate :relation, to: :zhost\n    def zhost = Struct.new(:relation).new(Zother.new(1, \"a\"))\n  end\n"),
 form.("an alias", "  class << self\n    def zmine#{rest}\n    alias_method :relation, :zmine\n  end\n"),
 form.("late", "  def self.zgo = define_singleton_method(:relation) { |*, **| Zother.new(1, \"a\") }\n")]
