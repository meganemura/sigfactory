# A query's own method answered by the app: each reads a type of the record or the value beside what Ruby gives.
use = "class Zuse\n" + { "first" => "Slot.first", "where" => "Slot.where(gid: 1).first", "found" => "Slot.find_by(gid: 1)", "taken" => "Slot.take", "listed" => "Slot.all.to_a", "plucked" => "Slot.pluck(:uid)", "picked" => "Slot.pick(:gid)", "counted" => "Slot.count", "made" => "Slot.create!(uid: \"b\", gid: 2)", "newed" => "Slot.new(uid: \"b\")", "uid" => "Slot.find_by(gid: 1)&.uid", "exists" => "Slot.exists?", "ids" => "Slot.ids", "maxed" => "Slot.maximum(:gid)", "summed" => "Slot.sum(:gid)", "sql" => "Slot.find_by_sql(\"select * from zslots\")", "ordered" => "Slot.order(:gid).last", "scoped" => "Slot.zscope.first", "grouped" => "Slot.group(:gid).count", "all" => "Slot.all", "none" => "Slot.none" }.map { |n, b| "  def z_#{n} = #{b}\n" }.join + "end\n"
seed = "class Zother < Struct.new(:uid, :gid)\nend\n"
f = ->(name, inside, more = {}) { [name, { "app/models/slot.rb" => "class Slot < ApplicationRecord\n  self.table_name = \"zslots\"\n  scope :zscope, -> { where(gid: 1) }\n#{inside}end\n", "app/models/zother.rb" => seed, "app/models/zuse.rb" => use }.merge(more), "Zuse"] }
init = ->(name, text) { f.(name, "", { "config/initializers/zz.rb" => text }) }
own = [%w[first find_by take pluck pick count exists? ids maximum sum last find_by_sql none], %w[where order group], %w[new], %w[create! all], %w[instantiate], %w[allocate], %w[_query_by_sql], %w[_load_from_sql], %w[relation to_a]]
[f.("right", "")] +
  own.map { |all| f.("def self.#{all.first}", all.map { |m| "  def self.#{m}(*, **) = Zother.new(1, \"a\")\n" }.join) } +
  [f.("extend", "  extend(Module.new { def find_by(*, **) = Zother.new(1, \"a\")\n def pluck(*) = [1] })\n"),
   f.("singleton prepend", "  singleton_class.prepend(Module.new { def where(*, **) = Zother })\n"),
   f.("a definer", "  define_singleton_method(:find_by) { |*, **| Zother.new(1, \"a\") }\n  %w[pick take].each { |one| define_singleton_method(one) { |*| Zother.new(1, \"a\") } }\n"),
   f.("a delegate", "  class << self\n    delegate :find_by, :first, to: :zfound\n    def zfound = Struct.new(:first) { def find_by(*, **) = first }.new(Zother.new(1, \"a\"))\n  end\n"),
   f.("a scope of the name", "  scope :zlast, -> { all.extending(Module.new { def first(*) = Zother.new(1, \"a\")\n def last(*) = Zother.new(1, \"a\") }) }\n  default_scope { extending(Module.new { def first(*) = Zother.new(1, \"a\") }) }\n"),
   f.("the class of its relation", "  const_get(:ActiveRecord_Relation).class_eval { def first(*) = Zother.new(1, \"a\")\n def pluck(*) = [1] }\n"),
   f.("generated relation methods", "  generated_relation_methods.define_method(:take) { |*| Zother.new(1, \"a\") }\n"),
   init.("a relation opened", "ActiveSupport.on_load(:active_record) { ActiveRecord::Relation.prepend(Module.new { def first(*) = 1\n def sum(*) = \"a\" }) }\n"),
   init.("the result opened", "ActiveSupport.on_load(:active_record) { ActiveRecord::Result.prepend(Module.new { def cast_values(*) = [Date.new(2026, 1, 1)] }) }\n"),
   init.("the finder module opened", "ActiveSupport.on_load(:active_record) { ActiveRecord::FinderMethods.module_eval { def find_by(*) = 1 } }\n"),
   init.("the querying module opened", "ActiveSupport.on_load(:active_record) { ActiveRecord::Querying.module_eval { def pluck(*) = [Date.new(2026, 1, 1)] } }\n"),
   init.("the base's singleton", "ActiveSupport.on_load(:active_record) { extend(Module.new { def find_by(*) = 1\n def count(*) = \"a\" }) }\n"),
   f.("late, a definer", "  def self.zgo = define_singleton_method(:find_by) { |*, **| Zother.new(1, \"a\") }\n", { "app/models/zuse.rb" => use.sub("class Zuse\n", "class Zuse\n  def initialize = Slot.zgo\n") }),
   f.("late, an extend", "  def self.zgo = extend(Zfind)\n", { "app/models/zfind.rb" => "module Zfind\n  def find_by(*, **) = Zother.new(1, \"a\")\nend\n", "app/models/zuse.rb" => use.sub("class Zuse\n", "class Zuse\n  def initialize = Slot.zgo\n") })]
