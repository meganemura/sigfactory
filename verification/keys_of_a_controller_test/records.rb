# frozen_string_literal: true

# A controller test that gives the segment of a path the String column of a record, one form a run and a booted copy of the shop each,
# since a form may change what the reader of the fixtures gives in the whole app. Rails runs the test first and says what the action
# read. "WRONG" is a String declared where the test gave another value, "open" a String that stayed untyped.
#
#   BUNDLE_GEMFILE=<checkout>/Gemfile bundle exec ruby records.rb CHECKOUT FORM
checkout, form = ARGV
$LOAD_PATH.unshift("#{checkout}/lib", "#{checkout}/test")
require "sigfactory"
require "fileutils"
require "open3"
require "minitest"
Minitest.singleton_class.define_method(:autorun) {}
require "test_helper"

MAIL = 'Mail.new(to: "b@example.com")'
SEND = ->(value) { "get :show, params: { key: #{value} }" }
ADA = SEND.("customers(:ada).to")
LIST = "class ListType < ActiveRecord::Type::Value\n  def cast(value) = Array(value)\n  def serialize(value) = Array(value).first\nend\n"
REOPEN = ->(body) { { "app/models/customer.rb" => ->(text) { text.sub("class Customer < ApplicationRecord\n") { "#{_1}#{body}" } } } }
# Name => [the body of the test, what stands before it in the class, files]
FORMS = {
  "fixture" => [ADA], "local" => ["buyer = customers(:ada)\n#{SEND.("buyer.to")}"], "variable" => [SEND.("@buyer.to"), "setup { @buyer = customers(:ada) }"], "method" => [SEND.("buyer.to"), "def buyer = customers(:ada)"],
  "slug" => [SEND.("customers(:ada).slug"), "", REOPEN.("  def slug = to\n")],
  # The reader of the fixtures gives something else.
  "stub_block" => ["stub(:customers, #{MAIL}) { #{ADA} }", "", { "test/support/stubs.rb" => "require \"minitest/mock\"\n" }],
  "own_def" => [ADA, "def customers(_) = #{MAIL}"], "helper_def" => [ADA, "include Mails", { "test/support/mails.rb" => "module Mails\n  def customers(_) = #{MAIL}\nend\n" }],
  "aliased" => [ADA, "def mails(_) = #{MAIL}\n  alias customers mails"], "alias_method" => [ADA, "def mails(_) = #{MAIL}\n  alias_method \"customers\", :mails"], "defined" => [ADA, "define_method(:customers) { |_| #{MAIL} }"],
  "computed" => [ADA, "%w[customers].each { |name| define_method(name) { |_| #{MAIL} } }"], "singleton" => ["define_singleton_method(:customers) { |_| #{MAIL} }\n#{ADA}"],
  "extended" => ["extend(Module.new { def customers(_) = #{MAIL} })\n#{ADA}"], "delegated" => [ADA, "delegate :customers, to: :post\n  def post = Class.new { def customers(_) = #{MAIL} }.new"],
  "controller_def" => [ADA, "include Lookups", { "app/controllers/concerns/lookups.rb" => "module Lookups\n  private def customers(_) = #{MAIL}\nend\n" }],
  "undone" => [ADA, "def method_missing(name, *) = name == :customers ? #{MAIL} : super\n  def respond_to_missing?(*) = true\n  undef_method(:customers) if method_defined?(:customers)"],
  "fixture_class" => [ADA, "class ListedCustomer < ActiveRecord::Base\n    self.table_name = \"customers\"\n    attribute :to, ListType.new\n  end\n  set_fixture_class customers: ListedCustomer\n  fixtures :all", { "test/support/lists.rb" => LIST }],
  "two" => [SEND.("customers(:ada, :bob).to"), "def self.run_order = :alpha\n  setup { Array.define_method(:to) { [\"x\"] } }"],
  # The record answers the name with something else.
  "stub_record" => ["buyer = customers(:ada)\nbuyer.stub(:to, [\"x\"]) { #{SEND.("buyer.to")} }", "", { "test/support/stubs.rb" => "require \"minitest/mock\"\n" }],
  "record_def" => ["buyer = customers(:ada)\ndef buyer.to = [\"x\"]\n#{SEND.("buyer.to")}"], "record_extended" => ["buyer = customers(:ada)\nbuyer.extend(Module.new { def to = [super] })\n#{SEND.("buyer.to")}"],
  "record_becomes" => ["buyer = customers(:ada).then { #{MAIL} }\n#{SEND.("buyer.to")}"], "second_write" => ["buyer = customers(:ada)\n[1].each { buyer = #{MAIL} }\n#{SEND.("buyer.to")}"],
  "matched" => ["buyer = customers(:ada)\n#{MAIL} => buyer\n#{SEND.("buyer.to")}"], "swapped" => ["buyer = customers(:ada)\nbinding.local_variable_set(:buyer, #{MAIL})\n#{SEND.("buyer.to")}"],
  "variable_set" => ["instance_variable_set(:@buyer, #{MAIL})\n#{SEND.("@buyer.to")}", "setup { @buyer = customers(:ada) }"], "variable_computed" => ["instance_variable_set([\"@bu\", \"yer\"].join, #{MAIL})\n#{SEND.("@buyer.to")}", "setup { @buyer = customers(:ada) }"],
  "own_column" => [SEND.("customers(:ada).to"), "", REOPEN.("  def to = [super]\n")],
  "slug_of_own" => [SEND.("customers(:ada).slug"), "", REOPEN.("  def slug = to\n  def to = [super]\n")], "slug_of_module" => [SEND.("customers(:ada).slug"), "", REOPEN.("  prepend(Module.new { def to = [super] })\n  def slug = to\n")],
  "slug_defined" => [SEND.("customers(:ada).slug"), "", REOPEN.("  def slug = to\n  define_method(:to) { [super()] }\n")], "slug_local" => [SEND.("customers(:ada).slug"), "", REOPEN.("  def slug\n    to = [1]\n    to\n  end\n")],
  "slug_given" => [SEND.("customers(:ada).slug"), "", REOPEN.("  def slug(to = [1]) = to\n")], "slug_nil" => [SEND.("customers(:ada).slug"), "", REOPEN.("  def slug = to\n  after_initialize { def self.to = [super] }\n")],
  "slug_single" => [SEND.("Customer.slug"), "", REOPEN.("  def self.slug = to\n  def self.method_missing(name, *) = name == :to ? [\"x\"] : super\n")], "slug_store" => [SEND.("customers(:ada).slug"), "", REOPEN.("  def slug = to\n  attribute :to, :json\n")],
  "macro" => [SEND.("customers(:ada).to"), "", REOPEN.("  mount_list :to\n").merge("vendor/tracking/tracking.rb" => ->(text) { "#{text}\nActiveSupport.on_load(:active_record) { extend(Module.new { def mount_list(name) = prepend(Module.new { define_method(name) { [super()] } }) }) }\n" })],
  "serialized" => [SEND.("customers(:ada).to"), "", REOPEN.("  serialize :to, coder: YAML, type: Array\n")], "after_find" => [ADA, "", REOPEN.("  after_find { singleton_class.define_method(:to) { [super()] } }\n")]
}.freeze
abort FORMS.keys.join(" ") unless form
body, before, files = FORMS.fetch(form)
Dir.mktmpdir do |dir|
  Shop.copy(dir, database: true)
  write = lambda do |path, text|
    at = File.join(dir, path)
    FileUtils.mkdir_p(File.dirname(at))
    File.write(at, text.is_a?(Proc) ? text.call(File.read(at)) : text)
  end
  write.(Sigfactory::Init::CONFIG, ->(text) { "#{text}\nSigfactory.infer_types = true\nSigfactory.check_tests = true\n" })
  write.("config/application.rb", ->(text) { text.sub('require "rails"', "require \"rails\"\nrequire \"action_controller/railtie\"\nrequire \"mail\"") })
  write.("db/schema.rb", ->(text) { text.sub('t.string "invite_token"') { "#{_1}\n    t.string \"to\", null: false, default: \"a\"" } })
  write.("config/routes.rb", "Rails.application.routes.draw { resources :parts, only: :show, param: :key }\n")
  write.("app/controllers/parts_controller.rb", "class PartsController < ActionController::Base\n  def show\n    @code = params[:key]\n    head :ok\n  end\nend\n")
  write.("test/fixtures/customers.yml", "ada:\n  name: Ada\n  to: ada\nbob:\n  name: Bob\n  to: bob\n")
  (files || {}).each { |path, text| write.(path, text) }
  write.("test/controllers/parts_controller_test.rb", "class PartsControllerTest < ActionController::TestCase\n  #{before}\n  def test_show\n    #{body.gsub("\n", "\n    ")}\n  end\nend\n")
  write.("tell.rb", <<~RUBY)
    ActiveRecord::Schema.verbose = false
    load "db/schema.rb"
    require "active_support/testing/autorun"
    require "active_record/fixtures"
    require "action_controller/test_case"
    Dir["test/support/{lists,stubs,mails}.rb"].each { |file| load file }
    class ActionController::TestCase
      include ActiveRecord::TestFixtures
      self.fixture_paths = ["test/fixtures"]
      fixtures :all
      setup { @routes = Rails.application.routes }
      teardown { puts "RAN \#{@controller.instance_variable_get(:@code).inspect}" }
    end
    load "test/controllers/parts_controller_test.rb"
  RUBY
  env = { "BUNDLE_GEMFILE" => File.join(dir, "Gemfile"), "RUBYOPT" => nil, "RUBYLIB" => nil }
  said, err, = Bundler.with_unbundled_env { Open3.capture3(env.compact, "ruby", "bin/rails", "runner", "tell.rb", chdir: dir) }
  File.delete(File.join(dir, "tell.rb"))
  gave = said[/^\.?RAN (.*)$/, 1]
  why = "#{said}#{err}"[/^(?:\S*Error|Minitest::\S+).*$|\w+Error.*$/].to_s[0, 160] if gave.nil? || gave == "nil"
  status, out, err = Shop.sigfactory(dir, "rbs")
  abort "#{form}: #{out}#{err}"[0, 600] unless status == 0
  type = File.read(File.join(dir, "sig/sigfactory/parts_controller.rbs"))[/^\s*@code: (.*)$/, 1]
  right = gave.to_s.start_with?("\"")
  puts "#{type ? (right ? "ok   " : "WRONG") : (right ? "open " : "ok   ")} #{form}: #{type || "untyped"} (gave #{gave || "nothing"}) #{why}"
end
