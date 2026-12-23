# frozen_string_literal: true

# Asks the rule on the texts alone (EveryValue), which another rule may hide
# in shop_cases.rb. It takes a checkout of sigfactory and a copy of the shop
# where `sigfactory facts` ran, and prints WRONG for each form that keeps a
# type. The forms that are not in a text (BOOTED) are not asked here.
checkout, shop = ARGV
$LOAD_PATH.unshift("#{checkout}/lib")
require "sigfactory"
load File.join(__dir__, "shop_cases.rb")

# [name, a text of the app, the name that is asked]
MORE = [
  ["an image by constantize", "class Crate\n  def draw(path) = \"Vips::Image\".constantize.new_from_file(path)\nend\n", "!="],
  ["an image by const_get", "class Crate\n  def draw(path) = Object.const_get(:Vips)::Image.new_from_file(path)\nend\n", "!="],
  ["an image as self of a block", "class Crate\n  def draw(path) = Vips::Image.new_from_file(path).instance_eval { show(self) }.size\nend\n", "!="],
  ["the transaction by method", "class Crate\n  def draw = ApplicationRecord.method(:transaction).call { |held| show(held) }\nend\n", "blank?"],
  ["every value of an event", "class Crate\n  def draw = ActiveSupport::Notifications.subscribe(\"sql.active_record\") { |*, payload| payload.each_value { show(_1) } }\nend\n", "blank?"],
  ["a method_missing on one object of a proxy", "PROXY = CrateProxy.new\ndef PROXY.method_missing(*) = 3\n", "nil?"],
  ["a String's own empty? on one object", "class Crate\n  def draw(text) = text.dup.tap { |x| def x.empty? = 3 }\nend\n", "blank?"]
].freeze
BOOTED = ["an own body under a prepended one", "a class with its own ==", "a body that calls its own raise", "a String with its own empty?", "a proxy for an object with its own send", "a transaction in a template"].freeze
Dir.chdir(shop)
workspace = Sigfactory::Workspace.new(Dir.pwd)
facts = workspace.facts
answers = facts.every_answers.transform_values { _1.with(apart: Sigfactory::EveryAnswer::APART.keys) }
own = Dir.glob("{app,config,lib,test,spec,db,script}/**/*.{rb,rake}").to_h { [_1, File.read(_1)] }
forms = FORMS.reject { BOOTED.include?(_1[0]) }.map { |name, files, body,| [name, files, body[/(?<=x\.)\w+\?/]] } + MORE.map { |name, text, asked| [name, { "app/models/crate.rb" => text }, asked] }
forms.each do |name, files, asked|
  texts = own.merge(files.reject { |path, _| path.end_with?(".erb") })
  ran = workspace.send(:ran, facts) | files.keys.select { _1.start_with?("app/models/", "config/initializers/") }
  workspace.define_singleton_method(:ran) { |_| ran }
  none = {}
  definitions = workspace.send(:later_definitions, none, texts, facts)
  why = Sigfactory::EveryValue.new(answers, definitions, texts, ran, facts.templates).reasons[asked]
  puts "#{why ? "away " : name == "control" ? "typed" : "WRONG"} #{name} #{why}"
end
