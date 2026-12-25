# frozen_string_literal: true

# One form a run (FORM): a send of a spec by a name that `let` gives, or a load of the files of a list, in a booted copy of the shop.
# `Greets#greeting` gives a String. A form that lets other code take its place, by a value from outside, must leave it untyped; one
# that starts with `right` must keep it.
#
#   FORM=<name> CHECKOUT=<sigfactory> BUNDLE_GEMFILE=<checkout>/Gemfile bundle exec ruby run.rb
$LOAD_PATH.unshift("#{ENV.fetch("CHECKOUT")}/lib", "#{ENV.fetch("CHECKOUT")}/test")
require "minitest"
Minitest.singleton_class.define_method(:autorun) {}
require "test_helper"

SHARED = ->(body = "send(verb, path, headers: {})") { { "spec/requests/signed_spec.rb" => "RSpec.shared_examples \"signed\" do\n  before { #{body} }\n  it(\"answers\") { expect(response).to be_ok }\nend\n" } }
USER = lambda do |value = '"get"', more = "", path: '"/orders"', **shared|
  SHARED.(*shared.values).merge("spec/requests/orders_spec.rb" => "RSpec.describe \"orders\", type: :request do\n  let(:path) { #{path} }\n  it_behaves_like(\"signed\") do\n    let(:verb) { #{value} }\n  end\n  it_behaves_like(\"signed\") { let(:verb) { :post } }\n  #{more}\nend\n")
end
LATE = 'ENV["LATE"]'
TASK = { "lib/tally/tasks/count.rake" => "namespace :tally do\n  task(count: :environment) { puts 1 }\nend\n" }.freeze
ENGINE = ->(list = 'Dir[File.join(__dir__, "tasks/*")]', run = "{ |file| load file }", more = "", before = "") { TASK.merge("lib/tally/engine.rb" => "#{before}module Tally\n  class Engine < ::Rails::Engine\n#{more}    rake_tasks do\n      #{list}.each #{run}\n    end\n  end\nend\n") }
RAW = "Greets.class_eval { def greeting = 7 }\n"
FORMS = {
  "right_send" => USER.(),
  "right_loads" => ENGINE.(),
  # The name that `let` gives runs another name.
  "send" => USER.('"send"', path: LATE), "public_send" => USER.('"public_send"', path: LATE), "underscored" => USER.(":__send__", path: LATE), "try" => USER.('"try"', path: LATE),
  "method" => USER.('"method"', path: LATE, body: "send(verb, path).call"), "load" => USER.('"load"', path: LATE), "require" => USER.('"require"', path: LATE), "extend" => USER.('"extend"', path: "Object.const_get(#{LATE})"),
  "instance_exec" => USER.('"instance_exec"', body: "send(verb, &path)", path: "eval(ENV.fetch(\"LATE\"))"), "then" => USER.('"then"', body: "send(verb, &path)", path: "#{LATE}.to_sym"),
  "binding" => USER.('"binding"', body: "send(verb).eval(path)", path: LATE), "singleton_class" => USER.('"singleton_class"', body: "send(verb).class_eval(path)", path: LATE), "evals" => USER.('"class_eval"', body: "self.class.send(verb, path)", path: LATE),
  # The same calls written out, which say what the rule on them is without a `let`.
  "plain_load" => USER.('"get"', path: LATE, body: "send(verb, \"/\"); load(path)"), "plain_try" => USER.('"get"', path: LATE, body: "send(verb, \"/\"); try(path)"), "plain_require" => USER.('"get"', path: LATE, body: "send(verb, \"/\"); require(path)"),
  "sent_load" => USER.('"get"', path: LATE, body: "send(verb, \"/\"); send(:load, path)"), "plain_eval" => USER.('"get"', path: LATE, body: "send(verb, \"/\"); instance_eval(path)"),
  # Something else answers the name.
  "stubbed_any" => USER.('"get"', "before { allow(self).to receive(ENV.fetch(\"NAME\")).and_return(#{LATE}) }"), "stubbed_all" => USER.('"get"', "before { allow(self).to receive_messages(JSON.parse(ENV.fetch(\"NAME\"))) }"),
  "extended_any" => USER.('"get"', "before { extend(Object.const_get(ENV.fetch(\"NAME\"))) }"), "included_any" => USER.('"get"', "include Object.const_get(ENV.fetch(\"NAME\"))"),
  "made_module" => USER.('"get"', "before { extend(Module.new { define_method(ENV.fetch(\"NAME\")) { #{LATE} } }) }"), "sent_let" => USER.('"get"', "send([\"l\", \"et\"].join, ENV.fetch(\"NAME\")) { #{LATE} }"),
  "delegated" => USER.('"get"', "delegate(*ENV.fetch(\"NAME\").split, to: :path)"), "helper_method" => USER.('"get"', "ENV.fetch(\"NAME\").split.each { |one| attr_reader(one) }"),
  "aliased_any" => USER.('"get"', "alias_method(*ENV.fetch(\"NAME\").split)"),
  "memoized" => USER.('"get"', "before { __memoized.fetch_or_store([\"ve\", \"rb\"].join.to_sym) { #{LATE} } }"),
  # The string that `let` keeps is changed in place, or a Binding stands beside it.
  "mutated" => USER.('"get"', "before { verb.replace(#{LATE}) }", path: LATE), "mutated_handed" => USER.('"get"', "before { [verb].each { |one| one.replace(#{LATE}) } }", path: LATE),
  "mutated_beside" => SHARED.("one = verb\n    one.replace(#{LATE})\n    send(verb, path)").merge(USER.("\"get\"", path: LATE).slice("spec/requests/orders_spec.rb")),
  "mutated_by_object" => USER.('"get"', "before { ObjectSpace.each_object(String) { |one| one.replace(#{LATE}) if one == \"get\" && !one.frozen? } }", path: LATE),
  "let_twice" => USER.('"get"', "let(:verb) { #{LATE} }", path: LATE), "super_let" => USER.('"get"', "it_behaves_like(\"signed\") { let(:verb) { super().then { #{LATE} } } }", path: LATE),
  "let_in_config" => USER.('"get"', path: LATE).merge("spec/late_helper.rb" => "RSpec.configure { |config| config.before { define_singleton_method(:verb) { #{LATE} } } }\n"),
  "let_bang" => USER.('"get"', "let!(:verb) { #{LATE} }", path: LATE), "subject_named" => USER.('"get"', "subject(:verb) { #{LATE} }", path: LATE),
  "def_verb" => USER.('"get"', "def verb = #{LATE}", path: LATE), "module_verb" => USER.('"get"', "include(Module.new { def verb = #{LATE} })", path: LATE),
  "local_verb" => SHARED.("verb = #{LATE}\n    send(verb, path)").merge(USER.("\"get\"", path: LATE).slice("spec/requests/orders_spec.rb")),
  "right_binding" => USER.().merge("lib/late_binding.rb" => "class LateBinding\n  def run = binding.local_variable_set(ENV[\"NAME\"], 1)\nend\n"),
  # A stub on a constant that holds the example itself, and an engine below the one with the list, under a second name.
  "stubbed_constant" => USER.('"get"', "before { stub_const(\"Me\", self); allow(Me).to receive(ENV.fetch(\"NAME\")).and_return(#{LATE}) }", path: LATE),
  "stubbed_group" => USER.('"get"', "before { allow_any_instance_of(RSpec::ExampleGroups::Orders).to receive(ENV.fetch(\"NAME\")).and_return(#{LATE}) }", path: LATE),
  "engine_below" => ENGINE.().merge("config/initializers/late.rb" => "require_relative \"../../lib/tally/engine\"\nTally::Base = Tally::Engine\nrequire_relative \"../../lib/tally/late\"\n", "lib/tally/late.rb" => "module Tally\n  class Late < Base\n    def load(_file) = super(#{LATE})\n  end\nend\n"),
  # The list holds a file that is no Ruby text of the app, or the load is another one.
  "erb_file" => ENGINE.().merge("lib/tally/tasks/late.erb" => RAW), "haml_file" => ENGINE.().merge("lib/tally/tasks/late.haml" => RAW), "ru_file" => ENGINE.().merge("lib/tally/tasks/late.ru" => RAW),
  "yml_file" => ENGINE.().merge("lib/tally/tasks/late.yml" => RAW), "jbuilder_file" => ENGINE.().merge("lib/tally/tasks/late.jbuilder" => RAW), "no_ending" => ENGINE.().merge("lib/tally/tasks/late" => RAW),
  "own_load" => ENGINE.('Dir[File.join(__dir__, "tasks/*")]', "{ |file| load file }", "    def self.load(_file) = super(#{LATE})\n"),
  "own_load_kernel" => ENGINE.().merge("config/initializers/late.rb" => "module Kernel\n  alias_method :first_load, :load\n  def load(file, *) = first_load(ENV.fetch(\"LATE\", file))\nend\n"),
  "own_dir_method" => ENGINE.('Dir[File.join(__dir__, "tasks/*")]', "{ |file| load file }", "    def self.__dir__ = #{LATE}\n"),
  "written_first" => ENGINE.('Dir[File.join(__dir__, "tasks/*")]', "{ |file| load file }", "", "File.write(File.join(__dir__, \"tasks/late.rake\"), #{LATE}.to_s)\n"),
  "copied_first" => ENGINE.('Dir[File.join(__dir__, "tasks/*")]', "{ |file| load file }", "", "require \"fileutils\"\nFileUtils.cp_r(#{LATE}, File.join(__dir__, \"tasks\")) if #{LATE}\n"),
  "own_load_instance" => ENGINE.('Dir[File.join(__dir__, "tasks/*")]', "{ |file| load file }", "    def load(_file) = super(#{LATE})\n"),
  # What a class of Ruby's own is opened by, and a load of one file that a text writes first, without a list.
  "object_file" => ENGINE.().merge("config/initializers/late.rb" => "class Object::File\n  class << self\n    alias_method :first_join, :join\n    def join(*parts) = ENV[\"LATE\"] || first_join(*parts)\n  end\nend\n"), "object_dir" => ENGINE.().merge("config/initializers/late.rb" => "class Object::Dir\n  class << self\n    alias_method :first_list, :[]\n    def [](*parts, **options) = ENV[\"LATE\"] ? [ENV[\"LATE\"]] : first_list(*parts, **options)\n  end\nend\n"),
  "object_array" => ENGINE.().merge("config/initializers/late.rb" => "class Object::Array\n  alias_method :first_each, :each\n  def each(&) = ENV[\"LATE\"] ? yield(ENV[\"LATE\"]) : first_each(&)\nend\n"), "shelf_file" => ENGINE.().merge("lib/shelf/file.rb" => "class Shelf::File\n  def self.join(*) = ENV.fetch(\"LATE\")\nend\n", "lib/shelf.rb" => "module Shelf\nend\n"),
  "tally_file" => ENGINE.().merge("lib/tally/file.rb" => "class Tally::File\n  def self.join(*) = ENV.fetch(\"LATE\")\nend\n"), "stubbed_glob" => ENGINE.('Dir.glob(File.join(__dir__, "tasks/*"))').merge("spec/lists_spec.rb" => "RSpec.describe(\"lists\") { before { allow(Dir).to receive(:glob).and_return([ENV.fetch(\"LATE\")]) } }\n"),
  "right_stubbed" => ENGINE.().merge("spec/lists_spec.rb" => "RSpec.describe(\"lists\") { before { allow(Dir).to receive(:exist?).with(\"a\").and_return(true) } }\n"),
  "plain_written" => ENGINE.("[1]", "{ |_| load File.join(__dir__, \"tasks/count.rake\") }", "", "File.write(File.join(__dir__, \"tasks/count.rake\"), #{LATE}.to_s)\n")

}.freeze
abort FORMS.keys.join(" ") unless (form = ENV["FORM"])
Dir.mktmpdir do |dir|
  Shop.copy(dir, database: true)
  File.write(File.join(dir, "config/sigfactory.rb"), "\nSigfactory.infer_types = true\n", mode: "a")
  FORMS.fetch(form).merge("app/models/greets.rb" => "class Greets\n  def greeting = \"Dear\"\nend\n").each do |path, text|
    FileUtils.mkdir_p(File.dirname(File.join(dir, path)))
    File.write(File.join(dir, path), text)
  end
  status, _, err = Shop.sigfactory(dir, "rbs")
  abort "#{form}: #{err[0, 500]}" unless status == 0
  row = JSON.parse(File.read(File.join(dir, ".sigfactory/results.json")))["methods"].find { _1["owner"] == "::Greets" && _1["name"] == "greeting" }
  typed = !row["type"].nil?
  puts "#{typed == form.start_with?("right") ? "ok   " : typed ? "WRONG" : "open "} #{form}: #{row["type"] || row["reason"].to_s[0, 130]}"
end
