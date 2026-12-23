# frozen_string_literal: true

# Calls on classes that answer names no signature holds, to ask of a
# checkout: is a call that runs reported, and is a misspelled one beside it
# still said?
#
#   BUNDLE_GEMFILE=<checkout>/Gemfile SIGFACTORY=<checkout> SHOP=<booted shop> \
#     bundle exec ruby calls.rb <new folder>
#
# Each case is a module of its own under app/models/ans. `order` gives the
# shop's order, whose total is 3.
require "bundler"
require "fileutils"
require "json"
require "open3"

ANSWER = "def method_missing(name, *) = name == :planned ? 3 : super\ndef respond_to_missing?(name, all = false) = name == :planned || super\n"
HOLD = "attr_reader :order\ndef initialize(order) = @order = order\n"

RUNS = {
  delegated: "class Row\n#{HOLD}delegate_missing_to :order\nend\ndef self.go = Row.new(order).total",
  delegated_ivar: "class Row\ndef initialize(order) = @order = order\ndelegate_missing_to :@order\nend\ndef self.go = Row.new(order).total",
  delegated_class: "class Row\nclass << self\ndelegate_missing_to :current\ndef current = @current ||= Struct.new(:total).new(3)\nend\nend\ndef self.go = Row.total",
  on_self: "class Row\n#{HOLD}delegate_missing_to :order\ndef shown = \"\#{total}\"\nend\ndef self.go = Row.new(order).shown",
  on_explicit_self: "class Row\n#{HOLD}delegate_missing_to :order\ndef shown = \"\#{self.total}\"\nend\ndef self.go = Row.new(order).shown",
  on_self_in_block: "class Row\n#{HOLD}delegate_missing_to :order\ndef shown = [1].map { total }\nend\ndef self.go = Row.new(order).shown",
  on_self_below: "class Base\n#{HOLD}delegate_missing_to :order\nend\nclass Row < Base\ndef shown = \"\#{self.total}\"\nend\ndef self.go = Row.new(order).shown",
  on_self_class: "class Row\nclass << self\n#{ANSWER}def shown = planned\nend\nend\ndef self.go = Row.shown",
  on_self_class_dot: "class Row\ndef self.method_missing(name, *) = name == :planned ? 3 : super\ndef self.shown = self.planned\nend\ndef self.go = Row.shown",
  in_module: "module Shown\n#{ANSWER}def shown = planned\nend\nclass Row\ninclude Shown\nend\ndef self.go = Row.new.shown",
  in_module_self: "module Shown\n#{ANSWER}def shown = self.planned\nend\nclass Row\ninclude Shown\nend\ndef self.go = Row.new.shown",
  module_itself: "module Settings\ndef self.method_missing(name, *) = name == :planned ? 3 : super\nend\ndef self.go = Settings.planned",
  module_extend_self: "module Settings\nextend self\n#{ANSWER}end\ndef self.go = Settings.planned",
  written: "class Row\n#{ANSWER}end\ndef self.go = Row.new.planned",
  written_private: "class Row\n#{ANSWER}private :method_missing, :respond_to_missing?\nend\ndef self.go = Row.new.planned",
  written_private_def: "class Row\nprivate\n#{ANSWER}end\ndef self.go = Row.new.planned",
  written_define: "class Row\ndefine_method(:method_missing) { |name, *| 3 }\nend\ndef self.go = Row.new.planned",
  define_super: "class Row\ndefine_method(:to_s) { super() }\nend\ndef self.go = Row.new.to_s",
  define_super_given: "class Row\ndefine_method(:respond_to?) { |name, all = false| super(name, all) }\nend\ndef self.go = Row.new.respond_to?(:a)",
  concern_other: "module Answers\nextend ActiveSupport::Concern\nincluded do\ndef planned = 3\nend\nend\nclass Row\ninclude Answers\nend\ndef self.go = Row.new.planned",
  concern_super: "module Answers\nextend ActiveSupport::Concern\nincluded do\ndef to_s = \"a\#{super}\"\nend\nend\nclass Row\ninclude Answers\nend\ndef self.go = Row.new.to_s",
  concern_class_methods: "module Answers\nextend ActiveSupport::Concern\nclass_methods do\ndef planned = 3\nend\nend\nclass Row\ninclude Answers\nend\ndef self.go = Row.planned",
  written_alias: "class Row\ndef any(name, *) = 3\nalias method_missing any\nend\ndef self.go = Row.new.planned",
  written_forward: "class Row\ndef method_missing(...) = 3\nend\ndef self.go = Row.new.planned",
  written_concern: "module Answers\nextend ActiveSupport::Concern\nincluded do\n#{ANSWER}end\nend\nclass Row\ninclude Answers\nend\ndef self.go = Row.new.planned",
  written_class_methods: "module Answers\nextend ActiveSupport::Concern\nclass_methods do\n#{ANSWER}end\nend\nclass Row\ninclude Answers\nend\ndef self.go = Row.planned",
  written_included: "module Answers\ndef self.included(base) = base.extend(Names)\nmodule Names\n#{ANSWER}end\nend\nclass Row\ninclude Answers\nend\ndef self.go = Row.planned",
  written_prepended: "module Answers\n#{ANSWER}end\nclass Row\nprepend Answers\nend\ndef self.go = Row.new.planned",
  written_through: "module Low\n#{ANSWER}end\nmodule Answers\ninclude Low\nend\nclass Row\ninclude Answers\nend\ndef self.go = Row.new.planned",
  written_struct: "Row = Struct.new(:order) do\n#{ANSWER}end\ndef self.go = Row.new(1).planned",
  written_struct_class: "class Row < Struct.new(:order)\n#{ANSWER}end\ndef self.go = Row.new(1).planned",
  written_data: "Row = Data.define(:order) do\n#{ANSWER}end\ndef self.go = Row.new(order: 1).planned",
  written_class_new: "Row = Class.new do\n#{ANSWER}end\ndef self.go = Row.new.planned",
  written_hash: "class Row < Hash\ndef method_missing(name, *) = fetch(name) { super }\ndef respond_to_missing?(name, all = false) = key?(name) || super\nend\ndef self.go = Row.new.merge!(planned: 3).planned",
  written_hash_of_new: "class Row < Hash\ndef method_missing(name, *) = fetch(name) { super }\ndef respond_to_missing?(name, all = false) = key?(name) || super\nend\ndef self.go\nrow = Row.new\nrow[:planned] = 3\nrow.planned\nend",
  written_array: "class Row < Array\n#{ANSWER}end\ndef self.go = Row.new([1]).planned",
  written_error: "class Fault < StandardError\n#{ANSWER}end\ndef self.go\nraise Fault\nrescue Fault => e\ne.planned\nend",
  written_basic: "class Row < BasicObject\ndef method_missing(name, *) = 3\nend\ndef self.go = Row.new.planned",
  writer: "class Row\ndef method_missing(name, *) = 3\nend\ndef self.go = (Row.new.planned = 4)",
  index: "class Row\ndef method_missing(name, *) = 3\nend\ndef self.go = Row.new[:planned]",
  updated: "class Row\ndef method_missing(name, *) = 3\nend\ndef self.go\nrow = Row.new\nrow.planned += 4\nend",
  or_written: "class Row\ndef method_missing(name, *) = nil\nend\ndef self.go\nrow = Row.new\nrow.planned ||= 4\nend",
  safe: "class Row\n#{ANSWER}end\ndef self.go = Row.new&.planned",
  to_proc: "class Row\n#{ANSWER}end\ndef self.go = [Row.new].map(&:planned)",
  to_proc_sum: "class Row\n#{ANSWER}end\ndef self.go = [Row.new].sum(&:planned)",
  in_ivar: "class Row\n#{ANSWER}end\nclass Page\ndef initialize = @row = Row.new\ndef shown = @row.planned\nend\ndef self.go = Page.new.shown",
  in_union: "class Row\n#{ANSWER}end\nclass Other\n#{ANSWER}end\ndef self.go = [Row.new, Other.new].map { _1.planned }",
  in_union_known: "class Row\n#{ANSWER}end\nclass Other\ndef planned = 4\nend\ndef self.go = [Row.new, Other.new].map { _1.planned }",
  in_intersection: "class Row\n#{ANSWER}end\ndef self.go\nrow = Row.new\nrow.is_a?(Comparable) ? 1 : row.planned\nend",
  super_call: "class Base\ndef method_missing(name, *) = 3\nend\nclass Row < Base\ndef planned = super + 1\nend\ndef self.go = Row.new.planned",
  simple: "class Row < SimpleDelegator\nend\ndef self.go = Row.new(order).total",
  simple_on_self: "class Row < SimpleDelegator\ndef shown = \"\#{total}\"\nend\ndef self.go = Row.new(order).shown",
  simple_below: "class Base < SimpleDelegator\nend\nclass Row < Base\ndef shown = \"\#{total}\"\nend\ndef self.go = Row.new(order).shown",
  delegate_class: "class Row < DelegateClass(Order)\nend\ndef self.go = Row.new(order).total",
  delegate_class_on_self: "class Row < DelegateClass(Order)\ndef shown = \"\#{total}\"\nend\ndef self.go = Row.new(order).shown",
  delegate_class_known: "class Row < DelegateClass(Array)\nend\ndef self.go = Row.new([1]).size",
  simple_new: "def self.go = SimpleDelegator.new(order).total",
  simple_class_new: "Row = Class.new(SimpleDelegator)\ndef self.go = Row.new(order).total",
  options: "class Row < ActiveSupport::OrderedOptions\nend\ndef self.go = Row.new.planned",
  options_new: "def self.go = ActiveSupport::OrderedOptions.new.planned",
  options_inherited: "def self.go = ActiveSupport::InheritableOptions.new(planned: 3).planned",
  options_config_x: "def self.go = Rails.configuration.x.planned",
  options_config_x_deep: "def self.go = Rails.configuration.x.planned.other",
  options_credentials: "def self.go = Rails.application.credentials.planned",
  options_config: "def self.go\nRails.configuration.planned = 3\nRails.configuration.planned\nend",
  zone_time: "def self.go = Time.current.nsec",
  zone_time_app: "class ::Time\ndef planned = 3\nend\ndef self.go = Time.current.planned",
  to_proc_simple: "class Row < SimpleDelegator\nend\ndef self.go = Order.all.map { Row.new(_1) }.map(&:total)",
  to_proc_each: "class Row < SimpleDelegator\nend\ndef self.go = [Row.new(order)].each(&:total)",
  to_proc_sort: "class Row < SimpleDelegator\nend\ndef self.go = [Row.new(order)].sort_by(&:total)",
  to_proc_plain: "def self.go = [1].map(&:to_s)",
  union_delegators: "class Row < SimpleDelegator\nend\nclass Other < SimpleDelegator\nend\ndef self.go = [Row.new(order), Other.new(order)].map { _1.total }",
  union_with_model: "class Row < SimpleDelegator\nend\ndef self.go = [Row.new(order), Order.first!].map { _1.total }",
  configurable: "class Row\ninclude ActiveSupport::Configurable\nend\ndef self.go = Row.config.planned",
  inquirer: "def self.go = \"live\".inquiry.live?",
  array_inquirer: "def self.go = [:phone].inquiry.phone?",
  duration: "def self.go = 3.days.numerator",
  attributes: "class Row\ninclude ActiveModel::AttributeMethods\ndef initialize(data) = @data = data\ndef attributes = @data\nprivate def attribute(name) = @data[name]\nend\ndef self.go = Row.new(\"planned\" => 3).planned",
  attributes_suffix: "class Row\ninclude ActiveModel::AttributeMethods\nattribute_method_suffix \"_short?\"\ndefine_attribute_methods :name\nattr_accessor :name\nprivate def attribute_short?(name) = send(name).to_s.size < 5\nend\ndef self.go = Row.new.name_short?",
  attributes_dirty: "class Row\ninclude ActiveModel::Dirty\ndefine_attribute_methods :name\nattr_reader :name\ndef name=(value)\nname_will_change!\n@name = value\nend\nend\ndef self.go\nrow = Row.new\nrow.name = 1\nrow.name_changed?\nend",
  attributes_declared: "class Row\ninclude ActiveModel::Attributes\nattribute :total\nend\ndef self.go = Row.new.total",
  model_written: "class Row < ApplicationRecord\nself.table_name = \"orders\"\n#{ANSWER.gsub("super", "super(name)").sub("super(name)\n", "super\n")}end\ndef self.go = Row.first!.planned",
  model_collection: "class Row < ApplicationRecord\nself.table_name = \"orders\"\nhas_many :line_items, foreign_key: :order_id\ndelegate_missing_to :line_items\nend\ndef self.go = Row.first!.pluck(:sku)",
  model_method: "class Row < ApplicationRecord\nself.table_name = \"orders\"\ndelegate_missing_to :extra\ndef extra = Struct.new(:planned).new(3)\nend\ndef self.go = Row.first!.planned",
  model_class: "class Row < ApplicationRecord\nself.table_name = \"orders\"\ndef self.method_missing(name, *) = name == :planned ? 3 : super\ndef self.respond_to_missing?(name, all = false) = name == :planned || super\nend\ndef self.go = Row.planned",
  generic: "class Row\ninclude Enumerable\ndef each = yield(1)\n#{ANSWER}end\ndef self.go = Row.new.planned",
  tapped: "class Row\n#{ANSWER}end\ndef self.go = Row.new.tap { _1.planned }.planned",
  controller: "class Page < ApplicationController\n#{ANSWER}def shown = planned\nend\ndef self.go = Page.new.shown",
}.freeze

# Misspelled, on a class that answers no such name. Each raises NoMethodError.
RAISES = {
  plain: "class Row\nend\ndef self.go = Row.new.totl",
  plain_on_self: "class Row\ndef shown = totl()\nend\ndef self.go = Row.new.shown",
  model: "def self.go = Order.first!.totl",
  model_other: "def self.go = Customer.first!.nmae",
  model_class_side: "def self.go = Order.totl",
  model_delegating: "def self.go = LineItem.new(order: order).totl",
  model_below: "class Row < Order\nend\ndef self.go = Row.new.totl",
  model_abstract: "class Base < ApplicationRecord\nself.abstract_class = true\nend\nclass Row < Base\nself.table_name = \"orders\"\nend\ndef self.go = Row.new.totl",
  relation: "def self.go = Order.where(total: 3).totl",
  declared: "class Row\ninclude ActiveModel::Attributes\nattribute :total\nend\ndef self.go = Row.new.totl",
  declared_model: "class Row\ninclude ActiveModel::Model\ninclude ActiveModel::Attributes\nattribute :total\nend\ndef self.go = Row.new.totl",
  form: "class Row\ninclude ActiveModel::Model\nattr_accessor :total\nend\ndef self.go = Row.new.totl",
  validations: "class Row\ninclude ActiveModel::Validations\nattr_accessor :total\nend\ndef self.go = Row.new.totl",
  dirty: "class Row\ninclude ActiveModel::Dirty\ndefine_attribute_methods :name\nattr_reader :name\nend\ndef self.go = Row.new.nmae",
  attribute_methods: "class Row\ninclude ActiveModel::AttributeMethods\nattribute_method_suffix \"_short?\"\ndefine_attribute_methods :name\nattr_accessor :name\nprivate def attribute_short?(name) = true\nend\ndef self.go = Row.new.nmae",
  to_proc_plain: "class Row\nend\ndef self.go = [Row.new].map(&:planned)",
  union_no_one: "class Row\n#{ANSWER}end\nclass Other\nend\ndef self.go = Other.new.planned",
  serialized: "class Row\ninclude ActiveModel::Serialization\nattr_accessor :total\nend\ndef self.go = Row.new.totl",
  other_side_class: "class Row\n#{ANSWER}end\ndef self.go = Row.planned",
  other_side_object: "class Row\nclass << self\n#{ANSWER}end\nend\ndef self.go = Row.new.planned",
  module_not_mixed: "module Answers\n#{ANSWER}end\nclass Row\nend\ndef self.go = Row.new.planned",
  child_answers: "class Base\nend\nclass Row < Base\n#{ANSWER}end\ndef self.go = Base.new.planned",
  same_last_name: "module Low\nclass Row\n#{ANSWER}end\nend\nclass Row\nend\ndef self.go = Row.new.planned",
  held: "class Row\n#{ANSWER}end\nclass Page\nattr_reader :row\ndef initialize = @row = Row.new\nend\ndef self.go = Page.new.planned",
  union_plain: "class Row\n#{ANSWER}end\nclass Other\nend\ndef self.go = [Row.new, Other.new].each { _1.planned }",
  union_nil: "class Row\n#{ANSWER}end\ndef self.go = [Row.new, nil].each { _1.planned }",
  controller: "class Page < ApplicationController\ndef shown = totl()\nend\ndef self.go = Page.new.shown",
  string: "def self.go = \"a\".totl",
  current: "def self.go = Current.totl",
}.freeze

root = File.expand_path(ARGV.fetch(0))
abort "#{root} is there" if File.exist?(root)
system("cp", "-a", ENV.fetch("SHOP"), root) or abort
FileUtils.rm_rf("#{root}/sig/sigfactory")
FileUtils.mkdir_p("#{root}/app/models/ans")
wanted = ENV["ONLY"]&.split(",")
cases = { runs: RUNS, raises: RAISES }.flat_map do |kind, all|
  all.filter_map { |name, text| ["#{kind}_#{name}", text] if wanted.nil? || wanted.include?(name.to_s) }
end.to_h
cases.each do |name, text|
  File.write("#{root}/app/models/ans/#{name}.rb", "module Ans\nmodule #{name.split("_").map(&:capitalize).join}\ndef self.order = Order.first!\n#{text}\nend\nend\n")
end
File.write("#{root}/run_ans.rb", <<~RUBY)
  Customer.delete_all; Order.delete_all
  Order.create!(customer: Customer.create!(name: "a", email: "b"), total: 3)
  ran = #{cases.keys.inspect}.to_h do |name|
    "Ans::\#{name.split("_").map(&:capitalize).join}".constantize.go
    [name, "runs"]
  rescue Exception => e
    [name, "\#{e.class}: \#{e.message.lines.first.to_s.strip[0, 80]}"]
  end
  File.write("ran.json", JSON.dump(ran))
RUBY
checkout = ENV.fetch("SIGFACTORY")
runs = Thread.new do
  log, = Bundler.with_unbundled_env { Open3.capture2e({ "RAILS_ENV" => "test" }, "bin/rails runner run_ans.rb", chdir: root) }
  File.exist?("#{root}/ran.json") ? JSON.parse(File.read("#{root}/ran.json")) : abort(log)
end
out, err, = Open3.capture3("ruby", "-I#{checkout}/lib", "#{checkout}/exe/sigfactory", "check", "--no-baseline", "app/models/ans", chdir: root)
said = out.scan(%r{^app/models/ans/(\w+)\.rb:\d+:\d+: \[\w+\] (.*)$}).group_by(&:first).transform_values { |rows| rows.map(&:last) }
abort "#{out.lines.last(5).join}#{err.lines.last(20).join}" if said.empty?
ran = runs.value
counts = Hash.new(0)
cases.each_key do |name|
  found = said[name]
  right = name.start_with?("runs_")
  word = right ? (found ? "FALSE" : "quiet") : (found ? "said" : "SILENT")
  counts[word] += 1
  note = (ran.fetch(name) == "runs") == right ? "" : " [#{ran.fetch(name)}]"
  puts "#{word.ljust(7)} #{name}#{note} #{found&.first.to_s[0, 140]}"
end
puts counts.map { |word, count| "#{word} #{count}" }.join(", ")
