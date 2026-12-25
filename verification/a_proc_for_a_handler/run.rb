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
  "struct_body" => { "app/models/choice.rb" => "class Choice < Struct.new(:proc)\n  WAY = { if: proc { 1 } }.freeze\nend\n", **BASKET.() }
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
