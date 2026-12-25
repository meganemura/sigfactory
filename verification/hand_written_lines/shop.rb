# frozen_string_literal: true

# The same question in the booted Shop app: a true signature line for one
# method of a module, and another object or another body that a type of the
# module's methods must count. Prints what Ruby gives beside the types that
# each checkout writes, one form an app.
#   bundle exec ruby -W0 shop.rb FORM CHECKOUT [CHECKOUT...]
require "json"
require "tmpdir"
require "fileutils"
require "open3"
S = "app/models/concerns/stamped.rb"
O = "app/models/ticket.rb"
LINE = "module Stamped\n  def seal: () -> ::String\nend\n"
MODULE = "module Stamped\n  def seal = 'a'\n  def shown = seal\n  def told = title\nend\n"
TICKET = "class Ticket\n  include Stamped\n  def title = 1\nend\n"
BASE = { S => MODULE, O => TICKET, "sig/stamps.rbs" => LINE }.freeze
page = ->(text) { { "app/models/page.rb" => text } }
start = ->(text) { { "config/initializers/stamps.rb" => "Rails.application.config.to_prepare do\n#{text}\nend\n" } }
# Module methods asked for, then files on top of BASE, then what Ruby runs.
MODEL = { S => "module Stamped\n  extend ActiveSupport::Concern\n  def seal = STAMPS.fetch(id)\n  def shown = seal.strip\n  def told = persisted?\nend\n", O => "class Ticket\nend\n", "app/models/coupon.rb" => "class Coupon < ApplicationRecord\n  include Stamped\nend\n" }.freeze
FORMS = {
  "right" => ["Stamped", {}, "p Ticket.new.shown, Ticket.new.told"],
  "two" => ["Stamped", page.("class Page\n  include Stamped\n  def title = nil\nend\n"), "p Page.new.told"],
  "prepend" => ["Stamped", page.("class Page\n  prepend Stamped\n  def title = nil\nend\n"), "p Page.new.told"],
  "on_load" => ["Stamped", { "config/initializers/stamps.rb" => "ActiveSupport.on_load(:active_record) { include Stamped }\n", "app/models/coupon.rb" => "class Coupon < ApplicationRecord\n  def title = nil\nend\n" }, "p Coupon.new.told"],
  "set_up" => ["Stamped", page.("class Page\n  def title = nil\nend\n").merge(start.("  Page.include(Stamped)")), "p Page.new.told"],
  "ruby_class" => ["Stamped", start.("  Set.class_eval { def title = nil }\n  Set.include(Stamped)"), "p Set.new.told"],
  "replaced" => ["Stamped", start.("  Stamped.class_eval { def seal = nil }"), "p Ticket.new.shown"],
  "replaced_later" => ["Stamped", { "app/models/turn.rb" => "class Turn\n  def go = Stamped.class_eval { def seal = nil }\nend\n" }, "Turn.new.go; p Ticket.new.shown"],
  "class_over" => ["Stamped", page.("class Page\n  include Stamped\n  def title = 2\n  def seal = nil\nend\n"), "p Page.new.shown"],
  "enum_over" => ["Stamped", { S => MODULE.gsub("seal", "paid?"), "sig/stamps.rbs" => LINE.sub("seal", "paid?"), "app/models/coupon.rb" => "class Coupon < ApplicationRecord\n  include Stamped\n  enum :percent, { paid: 1 }\n  def title = 1\nend\n" }, "p Coupon.new.shown"],
  "accessor_over" => ["Stamped", page.("class Page\n  include Stamped\n  attr_accessor(*%i[seal title])\nend\n"), "p Page.new.shown"],
  "given_page" => ["Stamped", page.("class Page\n  attr_accessor :seal, :title\n  def go = extend(Stamped)\nend\n"), "p Page.new.go.told"],
  "module_new" => ["Stamped", { S => MODULE.sub(/end\n\z/, "  Quiet = Module.new { def seal = nil }\nend\n") }.merge(start.("  Ticket.prepend(Stamped::Quiet)")), "p Ticket.new.shown"],
  "macro" => ["Stamped", { S => MODULE.sub(/end\n\z/, "  def self.on_ticket(&body) = Ticket.class_eval(&body)\n  on_ticket do\n    def seal = nil\n  end\nend\n"), O => "class Ticket\n  include(Stamped) if defined?(Late)\n  def title = 1\nend\n" }.merge(start.("  Ticket.include(Stamped)")), "p Ticket.new.shown"],
  "helper" => ["AheadHelper", { "app/helpers/ahead_helper.rb" => "module AheadHelper\n  def seal = 'a'\n  def shown = seal\n  def told = label\n  def label = 1\nend\n", "app/helpers/behind_helper.rb" => "module BehindHelper\n  def seal = nil\n  def label = nil\nend\n", "sig/stamps.rbs" => LINE.sub("Stamped", "AheadHelper") },
               "v = ActionView::Base.with_empty_template_cache.with_view_paths([]); v.extend(AheadHelper); v.extend(BehindHelper); p v.shown, v.told"],
  "helper_mailer" => ["MoneyHelper", { "app/helpers/money_helper.rb" => "module MoneyHelper\n  def amount(cents) = format('%d cents', cents)\n  def shown = store_name\n  def told = root_name\nend\n", "sig/stamps.rbs" => "module MoneyHelper\n  def amount: (::Integer) -> ::String\nend\n" }, "c = Class.new { include MoneyHelper; def store_name = nil; def root_name = nil }; p c.new.shown"],
  "class_methods" => ["Stamped::ClassMethods", { S => "module Stamped\n  extend ActiveSupport::Concern\n  class_methods do\n    def seal = 'a'\n    def shown = seal\n    def told = title\n  end\nend\n", O => "class Ticket\n  include Stamped\n  def self.title = 1\nend\n", "sig/stamps.rbs" => "module Stamped\n  module ClassMethods\n    def seal: () -> ::String\n  end\nend\n" }
    .merge(page.("class Page\n  include Stamped\n  class << self\n    attr_accessor :title\n    def seal = nil\n  end\nend\n")), "p Page.shown, Page.told"],
  "gem_module" => ["Rack::Request::Helpers", { O => "class Ticket\n  include Rack::Request::Helpers\n  def params = 1\nend\n", S => "module Stamped\nend\nmodule Rack::Request::Helpers\n  def seal = 'a'\n  def shown = seal\n  def told = params\nend\n", "sig/stamps.rbs" => "module Rack\n  class Request\n    module Helpers\n      def seal: () -> ::String\n    end\n  end\nend\n" }, "Stamped; p Rack::Request.new(Rack::MockRequest.env_for('/')).told"],
  "gem_module_start" => ["GlobalID::Identification", { O => "class Ticket\n  include GlobalID::Identification\n  def id = nil\nend\n", S => "module Stamped\nend\nmodule GlobalID::Identification\n  def seal = 'a'\n  def shown = seal\n  def told = id\nend\n", "sig/stamps.rbs" => "class GlobalID\n  module Identification\n    def seal: () -> ::String\n  end\nend\n" }, "Stamped; p Customer.create!(name: 'a').told"],
  "own_library_named" => ["Stamped", { "sig/stamps.rbs" => "module Stamped\n  def seal: () -> ::String\nend\nclass Set[unchecked out A]\n  include Stamped\nend\n" }.merge(start.("  Set.class_eval { def title = nil }\n  Set.include(Stamped)")), "p Set.new.told"],
  # A concern of a model, whose methods call what Rails gives a record.
  "model" => ["Stamped", MODEL, "p Coupon.new.told"],
  "model_two" => ["Stamped", MODEL.merge(page.("class Page\n  include Stamped\n  def persisted? = nil\nend\n")), "p Page.new.told"],
  "model_ruby_class" => ["Stamped", MODEL.merge(start.("  Set.class_eval { def persisted? = nil }\n  Set.include(Stamped)")), "p Set.new.told"],
  "model_given" => ["Stamped", MODEL.merge(page.("class Page\n  def persisted? = nil\n  def go = extend(Stamped)\nend\n")), "p Page.new.go.told"],
  "model_given_any" => ["Stamped", MODEL.merge(page.("class Page\n  def persisted? = nil\n  def go(with) = extend(with)\nend\n")), "p Page.new.go(Stamped).told"],
  "model_class_new" => ["Stamped", MODEL.merge(page.("class Page\n  def persisted? = nil\n  def self.make = Class.new(self) { include Stamped }.new\nend\n")), "p Page.make.told"],
  "model_struct" => ["Stamped", MODEL.merge(page.("Page = Struct.new(:persisted?) { include Stamped }\n")), "p Page.new(nil).told"],
  "model_test" => ["Stamped", MODEL.merge("test/models/stamped_test.rb" => "class StampedTest < ActiveSupport::TestCase\n  include Stamped\n  def persisted? = nil\nend\n"), "p 0"],
  "model_lib" => ["Stamped", MODEL.merge("lib/tasks/page.rake" => "class RakePage\n  include Stamped\n  def persisted? = nil\nend\n"), "load %(lib/tasks/page.rake); p RakePage.new.told"],
  "model_below" => ["Stamped", MODEL.merge("app/models/gift_coupon.rb" => "class GiftCoupon < Coupon\n  def persisted? = nil\nend\n"), "p GiftCoupon.new.told"],
  "self_line" => ["Stamped", { "sig/stamps.rbs" => LINE.sub("Stamped", "Stamped : ::Ticket") }.merge(page.("class Page\n  include Stamped\n  def title = nil\nend\n")), "p Page.new.told"]
}.freeze
return if ARGV.empty?

form, *checkouts = ARGV
owner, files, code = FORMS.fetch(form)
seen = checkouts.map do |checkout|
  Thread.new do
    Dir.mktmpdir do |dir|
      FileUtils.cp_r("#{ENV.fetch("SHOP", "/tmp/hwl-shop")}/.", dir)
      File.write("#{dir}/config/sigfactory.rb", "\nSigfactory.infer_types = true\n", mode: "a")
      BASE.merge(files).each { |path, text| (ENV["LINE"] == "0" && path.start_with?("sig/")) || (FileUtils.mkdir_p(File.dirname("#{dir}/#{path}")) && File.write("#{dir}/#{path}", text)) }
      plain = ENV.keys.grep(/\ABUNDLE|RUBYOPT|RUBYLIB/).to_h { [_1, nil] }
      ruby = checkout == checkouts.first ? Open3.capture2e(plain, "bin/rails", "runner", code, chdir: dir).first : nil
      out, status = Open3.capture2e({ "BUNDLE_GEMFILE" => "#{checkout}/Gemfile" }, "bundle", "exec", "ruby", "-W0", "-I#{checkout}/lib", "#{checkout}/exe/sigfactory", "rbs", chdir: dir)
      rows = status.success? ? JSON.parse(File.read("#{dir}/.sigfactory/results.json"))["methods"].select { _1["owner"] == "::#{owner}" && %w[shown told].include?(_1["name"]) } : []
      [ruby, "  #{File.basename(checkout)}: #{rows.map { "#{_1["name"]} #{_1["type"] || "untyped (#{_1["reason"].to_s[0, 110]})"}" }.join(" | ")}#{" FAILED #{out[-300..]}" if rows.empty?}"]
    end
  end
end.map(&:value)
puts "== #{form}: Ruby #{seen[0][0].to_s.lines.last(3).join.split("\n").join(", ")[0, 160]}", seen.map(&:last)
