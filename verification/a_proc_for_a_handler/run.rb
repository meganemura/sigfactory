# frozen_string_literal: true

# One form a run: `reject_if: proc { }` in the body of a record of the shop, beside code that may give the class another `proc`, or a
# handler that takes what the proc gives for a name. A `proc` that gives ENV["VERB"] names any method, so a private helper that a call
# by name may reach (`GreetsHelper#tidy`) must have an untyped parameter. The forms named `right` must keep it typed.
#
#   FORM=<name> CHECKOUT=<sigfactory> BUNDLE_GEMFILE=<checkout>/Gemfile bundle exec ruby run.rb
$LOAD_PATH.unshift("#{ENV.fetch("CHECKOUT")}/lib", "#{ENV.fetch("CHECKOUT")}/test")
Dir.chdir(ENV.fetch("CHECKOUT"))
require "minitest"
Minitest.singleton_class.define_method(:autorun) {}
require "test_helper"

PROC = "def proc(&block) = ENV[\"VERB\"] || Proc.new(&block)"
LATE = "config/initializers/late.rb"
BASKET = ->(more = "", line: "accepts_nested_attributes_for :orders, reject_if: proc { |row| row[\"note\"].blank? }", tail: "") { { "app/models/basket.rb" => "class Basket < ApplicationRecord\n  self.table_name = \"customers\"\n  has_many :orders, foreign_key: :customer_id\n#{more}  #{line}\nend\n#{tail}" } }
# A definition by a name from outside, which may be `proc`, on a class of the app.
ANY = "ENV[\"NAMES\"].to_s.split.each { |name| define_singleton_method(name) { |&block| ENV[\"VERB\"] || block } }"
WARE = ->(inside = "  #{ANY}\n") { { "app/models/ware.rb" => "class Ware < ApplicationRecord\n  self.table_name = \"customers\"\n#{inside}end\n" } }
UNDER = ->(files, from = "< ApplicationRecord", to = "< Ware") { files.transform_values { |text| text.sub(from, to) } }
FORMS = {
  "right" => BASKET.(),
  "extended_unknown" => BASKET.("  extend(Object.const_get(ENV[\"MOD\"])) if ENV[\"MOD\"]\n"),
  "extended_new" => BASKET.("  extend(Module.new { #{PROC} })\n"),
  "extended_built" => BASKET.("  extend(Module.new { define_method([\"pr\", \"oc\"].join) { |&block| ENV[\"VERB\"] || block } })\n"),
  "def_on_record" => { LATE => "Rails.application.config.to_prepare { def ApplicationRecord.proc(&) = ENV[\"VERB\"] || super }\n", **BASKET.() },
  "on_load" => { LATE => "module Late\n  #{PROC}\nend\nActiveSupport.on_load(:active_record) { extend Late }\n", **BASKET.() },
  "concern" => { "app/models/concerns/wide.rb" => "module Wide\n  extend ActiveSupport::Concern\n  class_methods do\n    #{PROC}\n  end\nend\n", **BASKET.("  include Wide\n") },
  "concern_nested" => { "app/models/concerns/wide.rb" => "module Wide\n  extend ActiveSupport::Concern\n  module ClassMethods\n    #{PROC}\n  end\nend\n", **BASKET.("  include Wide\n") },
  "kernel_module_eval" => { LATE => "Kernel.module_eval do\n  #{PROC}\nend\n", **BASKET.() },
  "main_def" => { LATE => "#{PROC}\n", **BASKET.() },
  "own_kernel_name" => { LATE => "KER = Kernel\nmodule KER\n  #{PROC}\nend\n", **BASKET.() },
  "object_kernel" => { LATE => "module Object::Kernel\n  #{PROC}\nend\n", **BASKET.() },
  "eval_text" => { LATE => "Object.class_eval(ENV[\"CODE\"].to_s)\n", **BASKET.() },
  "in_a_rake_file" => { "lib/tasks/late.rake" => "#{PROC}\n", **BASKET.() },
  "in_a_ru_file" => { "config.ru" => "require_relative \"config/environment\"\nclass Object\n  #{PROC}\nend\nrun Rails.application\n", **BASKET.() },
  "in_a_ru_file_two_lines" => { "config.ru" => "require_relative \"config/environment\"\nclass Object\n  def \\\n    proc(&) = ENV[\"VERB\"] || super\nend\nrun Rails.application\n", **BASKET.() },
  "gives_a_name" => BASKET.(line: "validates :email, presence: true, if: proc { ENV[\"VERB\"] }"),
  "rescue_with" => { "app/controllers/baskets_controller.rb" => "class BasketsController < ApplicationController\n  rescue_from StandardError, with: proc { ENV[\"VERB\"] }\nend\n", **BASKET.() },
  "sent_result" => { "app/models/choice.rb" => "class Choice\n  WAY = { with: proc { ENV[\"VERB\"] } }.freeze\n  def run(on) = on.send(WAY[:with].call, \"x\", \"y\")\nend\n", **BASKET.() },
  "macro_calls_it" => { "app/models/choice.rb" => "class Choice\n  def self.on(if:) = @way = binding.local_variable_get(:if)\n  def self.way = @way\n  on if: proc { ENV[\"VERB\"] }\n  def run(on) = on.public_send(self.class.way.call.to_s)\nend\n", **BASKET.() },
  "struct_body" => { "app/models/choice.rb" => "class Choice < Struct.new(:proc)\n  WAY = { if: proc { 1 } }.freeze\nend\n", **BASKET.() },
  # The class that gets the method stands above the one whose body calls `proc`, or beside it.
  "right_apart" => { **WARE.(), **BASKET.() },
  "on_parent" => { **WARE.(), **UNDER.(BASKET.()) },
  "on_parent_outside" => { **WARE.(""), LATE => "Rails.application.config.to_prepare { Ware.define_singleton_method(ENV[\"NAME\"]) { |&block| ENV[\"VERB\"] || block } if ENV[\"NAME\"] }\n", **UNDER.(BASKET.()) },
  "on_itself" => BASKET.("  #{ANY}\n"),
  "on_grandparent" => { **WARE.(), "app/models/crate.rb" => "class Crate < Ware\nend\n", **UNDER.(BASKET.(), "< ApplicationRecord", "< Crate") },
  "nested_parent" => { "app/models/deep.rb" => "module Deep\nend\n", "app/models/deep/ware.rb" => "class Deep::Ware < ApplicationRecord\n  self.table_name = \"customers\"\n  #{ANY}\nend\n", **UNDER.(BASKET.(), "< ApplicationRecord", "< Deep::Ware") },
  "concern_body" => { **WARE.(), "app/models/concerns/wide.rb" => "module Wide\n  extend ActiveSupport::Concern\n  included do\n    has_many :orders, foreign_key: :customer_id\n    accepts_nested_attributes_for :orders, reject_if: proc { |row| row[\"note\"].blank? }\n  end\nend\n", "app/models/basket.rb" => "class Basket < Ware\n  self.table_name = \"customers\"\n  include Wide\nend\n" },
  "class_new_body" => { **WARE.(), **UNDER.(BASKET.(), "class Basket < ApplicationRecord", "Basket = Class.new(Ware) do") },
  "class_eval_body" => { **WARE.(), "app/models/basket.rb" => "class Basket < Ware\n  self.table_name = \"customers\"\n  has_many :orders, foreign_key: :customer_id\nend\nBasket.class_eval do\n  accepts_nested_attributes_for :orders, reject_if: proc { |row| row[\"note\"].blank? }\nend\n" },
  "chosen_parent" => { **WARE.(), **UNDER.(BASKET.(), "< ApplicationRecord", "< (ENV[\"NAMES\"] ? Ware : ApplicationRecord)") },
  "with_options_body" => { **WARE.(), **UNDER.(BASKET.(line: "with_options(allow_destroy: true) { |one| one.accepts_nested_attributes_for :orders, reject_if: proc { |row| row[\"note\"].blank? } }")) },
  "singleton_body" => { **WARE.(), **UNDER.(BASKET.(line: "class << self\n    HANDLER = { if: proc { 1 } }\n  end")) },
  "in_a_class_method" => { **WARE.(), **UNDER.(BASKET.(line: "def self.late = accepts_nested_attributes_for(:orders, reject_if: proc { |row| row[\"note\"].blank? })")) },
  "a_module_extended" => { "app/models/concerns/handy.rb" => "module Handy\n  ENV[\"NAMES\"].to_s.split.each { |name| define_method(name) { |&block| ENV[\"VERB\"] || block } }\nend\n", **BASKET.("  extend Handy\n") },
  "a_kind_of_module" => { "app/models/kind.rb" => "class Kind < Module\n  def initialize(name)\n    super()\n    define_method(name) { |&block| ENV[\"VERB\"] || block }\n  end\nend\n", **BASKET.("  extend(Kind.new(ENV.fetch(\"NAME\", \"a\")))\n") }
}.freeze
abort FORMS.keys.join(" ") unless (form = ENV["FORM"])
Dir.mktmpdir do |dir|
  Shop.copy(dir, database: true)
  File.write(File.join(dir, "config/sigfactory.rb"), "\nSigfactory.infer_types = true\n", mode: "a")
  FORMS.fetch(form).merge("app/helpers/greets_helper.rb" => "module GreetsHelper\n  def greeting = tidy(\"Dear\", 1)\n\n  private\n\n  def tidy(word, size) = word * size\nend\n").each do |path, text|
    FileUtils.mkdir_p(File.dirname(File.join(dir, path)))
    File.write(File.join(dir, path), text)
  end
  status, _, err = Shop.sigfactory(dir, "rbs")
  abort "#{form}: #{err[0, 400]}" unless status == 0
  row = JSON.parse(File.read(File.join(dir, ".sigfactory/results.json")))["parameters"].find { _1["owner"] == "::GreetsHelper" }
  typed = !row["type"].nil?
  puts "#{typed == form.start_with?("right") ? "ok   " : typed ? "TYPED" : "open "} #{form}: #{row["type"] || row["reason"].to_s[0, 130]}"
end
