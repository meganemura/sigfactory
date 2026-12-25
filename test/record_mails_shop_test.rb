# frozen_string_literal: true

require "test_helper"
require "support/devise_stand_in"

# Devise's line in a booted copy of the shop, `devise_mailer.send(notification,
# self, *args)`, beside a stand-in for the gem. The name may be any, so what the
# mailer's class answers and writes stays untyped, and the rest of the app
# keeps its types. Where a record may stand for a name, nothing does.
class RecordMailsShopTest < Minitest::Test
  SENDS = <<~RUBY
    include Devise::Models::Authenticatable

    def notify(notification, *args) = devise_mailer.send(notification, self, *args)
    def greeting = "Dear customer"
  RUBY
  # Every way the call may write a value of an unknown class.
  MAILERS = <<~RUBY
    class RootMailer < ActionMailer::Base
      cattr_accessor :kept, default: 7
      @base = 7
      class << self
        attr_accessor :base
        def based = @base
      end
      def self.seen = kept
    end
  RUBY
  WRITTEN = <<~RUBY
    class LetterMailer < RootMailer
      class << self
        def answer(value) = value
        def told = answer(1)
      end
      attr_accessor :seat
      def initialize
        super
        @seat = 7
      end
      def letter(customer) = mail(to: customer.email, body: "x")
    end
  RUBY
  READER = <<~RUBY
    class ReadsMailers
      def kept = RootMailer.seen
      def based = LetterMailer.based
      def told = LetterMailer.told
      def number = 7
    end
  RUBY

  # A private method of a module: the mailer's class runs it where the module
  # extends it or a class above it, in production alone too. Another mailer, or
  # the views, do not.
  COUNTED = {
    "Extended" => ["app/mailers/letter_mailer.rb", "LetterMailer.extend(Extended)\n"],
    "Included" => ["app/mailers/root_mailer.rb", "class << RootMailer\n  include Included\nend\n"],
    "Late" => ["config/initializers/late.rb", "ActiveSupport.on_load(:action_mailer) { extend Late }\n"],
    "Production" => ["config/initializers/production.rb", "Rails.application.config.to_prepare { LetterMailer.extend(Production) if Rails.env.production? }\n"],
    "Mixed" => ["app/mailers/letter_mailer.rb", "class LetterMailer\n  include Mixed\nend\n"],
    "Viewed" => ["app/helpers/application_helper.rb", "module ApplicationHelper\n  include Viewed\nend\n"],
    "Elsewhere" => ["config/initializers/elsewhere.rb", "Rails.application.config.to_prepare { Devise::Mailer.extend(Elsewhere) }\n"]
  }.freeze
  def results(more, roles: nil, files: {})
    Dir.mktmpdir do |top|
      dir = File.join(top, "shop")
      FileUtils.mkdir_p(dir)
      Shop.copy(dir, database: true)
      DeviseStandIn.lay(dir)
      File.write(File.join(top, "devise/lib/roles.rb"), roles) if roles
      File.write(File.join(dir, "config/sigfactory.rb"), "\nSigfactory.infer_types = true\n", mode: "a")
      Probe.write(dir, "config/initializers/devise.rb", "Devise.setup do |config|\n  config.mailer = \"LetterMailer\"\nend\n")
      { "app/mailers/root_mailer.rb" => MAILERS, "app/mailers/letter_mailer.rb" => WRITTEN, "app/models/reads_mailers.rb" => READER }.each { |path, text| Probe.write(dir, path, text) }
      COUNTED.each do |name, (path, line)|
        Probe.write(dir, "app/models/#{name.downcase}.rb", "module #{name}\n  private def tally(_customer, count) = count\n  def total = tally(nil, 1)\nend\n")
        File.write(File.join(dir, path), line, mode: "a")
      end
      files.each { |path, text| Probe.write(dir, path, text) }
      model = File.join(dir, "app/models/customer.rb")
      File.write(model, "#{"require \"roles\"\n" if roles}#{File.read(model).sub(/^end\s*\z/) { "\n#{SENDS}#{more}end\n" }}")
      status, _out, err = Shop.sigfactory(dir, "rbs")
      assert_equal 0, status, err
      JSON.parse(File.read(File.join(dir, ".sigfactory/results.json")))
    end
  end

  def types(rows, *names) = names.to_h { |owner, name| [name, rows.fetch("methods").find { _1["owner"] == owner && _1["name"] == name }&.fetch("type")] }

  def test_the_line_takes_the_types_of_the_mailer_alone
    Shop.require!(self)
    rows = results("")
    assert_equal({ "greeting" => "::String", "number" => "::Integer" }, types(rows, ["::Customer", "greeting"], ["::ReadsMailers", "number"]))
    assert_equal({ "kept" => nil, "based" => nil, "told" => nil }, types(rows, ["::ReadsMailers", "kept"], ["::ReadsMailers", "based"], ["::ReadsMailers", "told"]))
    variables = rows.fetch("variables").to_h { [_1["name"], _1["type"]] }
    assert_equal [nil, nil], variables.values_at("@seat", "@base")
    assert_nil rows.fetch("parameters").find { _1["method"] == "letter" }&.fetch("type")
    counted = rows.fetch("parameters").select { _1["parameter"] == "count" }
    assert_equal COUNTED.keys.sort.to_h { ["::#{_1}", ("::Integer" if %w[Elsewhere Viewed].include?(_1))] }, counted.to_h { [_1["owner"], _1["type"]] }.sort.to_h
  end

  # A page that mixes a module in, and a concern whose ClassMethods code sets.
  { "page" => ["app/views/orders/free.html.erb", "<% LetterMailer.extend(Elsewhere) %>\n"],
    "constant" => ["config/initializers/wide.rb", "Rails.application.config.to_prepare { Rooted.const_set(:ClassMethods, Elsewhere) }\n"] }.each do |name, (path, text)|
    define_method("test_a_#{name}_that_may_mix_a_module_into_the_mailer_counts_for_all") do
      Shop.require!(self)
      rows = results("", files: { path => text, "app/mailers/rooted.rb" => "module Rooted\n  extend ActiveSupport::Concern\nend\n" })
      assert_nil rows.fetch("parameters").find { _1["parameter"] == "count" && _1["owner"] == "::Elsewhere" }.fetch("type")
    end
  end

  # `reject_if: proc { }` in a model takes Ruby's own proc: what the line may
  # define is on the mailer, and what the loop defines on the objects of Loop.
  BASKET = "class Basket < ApplicationRecord\n  self.table_name = \"customers\"\n  has_many :orders, foreign_key: :customer_id\n  accepts_nested_attributes_for :orders, reject_if: proc { |row| row[\"note\"].blank? }\nend\n"
  GREETS = "module GreetsHelper\n  def greeting = tidy(\"Dear\", 1)\n\n  private\n\n  def tidy(word, size) = word * size\nend\n"
  { "stands_beside_the_line" => ["app/models/loop.rb", "class Loop\n  ENV.to_a.first(1).each { |name, _| define_method(name) { 1 } }\nend\n", "::String"],
    "of_a_mailer_does_not" => ["app/mailers/letter_mailer.rb", "#{WRITTEN}class LetterMailer\n  OPTIONS = { reject_if: proc { 1 } }\nend\n", nil] }.each do |name, (path, text, type)|
    define_method("test_a_proc_#{name}") do
      Shop.require!(self)
      rows = results("", files: { "app/models/basket.rb" => BASKET, "app/helpers/greets_helper.rb" => GREETS, path => text })
      found = rows.fetch("parameters").find { _1["parameter"] == "word" && _1["owner"] == "::GreetsHelper" }
      assert_equal [type], [found.fetch("type")], found["reason"]
    end
  end

  # Ruby asks the record for a name, and it gives one: `define_method` works.
  def test_a_record_that_stands_for_a_name_takes_every_type
    Shop.require!(self)
    rows = results("private def to_str = \"greeting\"\n")
    assert_equal({ "greeting" => nil, "number" => nil }, types(rows, ["::Customer", "greeting"], ["::ReadsMailers", "number"]))
  end

  # A gem that answers `is_admin?` in method_missing, and one that answers any
  # name with a word that `to_str` has too.
  ROLES = <<~RUBY
    module Roles
      def self.shortcuts = true

      def method_missing(method, *args, &block)
        if method.to_s.match(/^is_(\\w+)[?]$/)
          return $1 == "admin"
        end if Roles.shortcuts
        super
      end
    end
  RUBY

  def test_a_method_missing_that_hands_the_name_on_takes_no_type
    Shop.require!(self)
    asked = [["::Customer", "greeting"], ["::ReadsMailers", "number"], ["::ReadsMailers", "told"]]
    assert_equal({ "greeting" => "::String", "number" => "::Integer", "told" => nil }, types(results("include Roles\n", roles: ROLES), *asked))
    wide = ROLES.sub("/^is_(\\w+)[?]$/", "/_(\\w+)$/").sub("$1 == \"admin\"", "\"greeting\"")
    assert_equal({ "greeting" => nil, "number" => nil, "told" => nil }, types(results("include Roles\n", roles: wide), *asked))
  end

  # The booted record has no such method, and a method of the app gives it one.
  def test_a_module_of_a_gem_that_is_mixed_in_later_takes_every_type
    Shop.require!(self)
    wide = "module Wide\n  def to_str = \"greeting\"\nend\n"
    rows = results("include Roles\ndef self.widen = include(Wide)\n", roles: ROLES + wide)
    assert_equal({ "greeting" => nil, "number" => nil }, types(rows, ["::Customer", "greeting"], ["::ReadsMailers", "number"]))
  end

  # A module with no name in a class that is no record, and one of a gem that
  # only adds a method, leave the types, until a text gives that one a name.
  def test_a_module_that_changes_no_record_leaves_the_types
    Shop.require!(self)
    calm = "module Wide\n  def breadth = 1\nend\n"
    kept = "include Roles\ndef self.widen = include(Wide)\nclass Limit\n  include Module.new { def limit = 6 }\nend\n"
    assert_equal({ "greeting" => "::String" }, types(results(kept, roles: ROLES + calm), ["::Customer", "greeting"]))
    opened = kept.sub("widen = include(Wide)", "widen = Wide.define_method(:to_str) { name }.then { include(Wide) }")
    assert_equal({ "greeting" => nil }, types(results(opened, roles: ROLES + calm), ["::Customer", "greeting"]))
  end

  # Rails' own method_missing hands what it does not know to the one behind it.
  def test_a_method_missing_on_every_object_takes_every_type
    Shop.require!(self)
    behind = "module Wide\n  def method_missing(method, ...) = method == :to_str && Customer === self ? \"greeting\" : super\nend\nObject.include(Wide)\n"
    assert_equal({ "greeting" => nil }, types(results("include Roles\n", roles: ROLES + behind), ["::Customer", "greeting"]))
  end
end
