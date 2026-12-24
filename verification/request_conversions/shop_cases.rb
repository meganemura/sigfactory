# frozen_string_literal: true

# A conversion of `params[:item]` that gives something else than Ruby's own does. In the form of
# bin/probe, one form a shop: ONLY names it. `right` is the control.
HEAD = "class CratesController < ActionController::Base\n"
ITEM = "  private\n\n  def item = params[:item].to_i\nend\n"
ODD = "class Odd\n  def to_i = nil\n  def to_s = nil\nend\n"
SHOWN = "#{HEAD}  def show = @told = item\n\n#{ITEM}".freeze
SEARCH = "class Search\n  def initialize(params)\n    @params = params\n  end\n\n  def item = params[:item].to_i\n\n  private\n\n  attr_accessor :kept\n  READER\nend\n"
ASKED = "#{HEAD}  def show = @told = Search.new(params).item\nend\n".freeze
JOB = "class Later\n  def go = Search.new(ActionController::Parameters.new(item: Odd.new)).item\nend\n"
FORMS = {
  "right" => { "crates" => SHOWN },
  "missing" => { "crates" => SHOWN, "write" => { "config/initializers/odd.rb" => "class Array\n  def method_missing(name, ...) = nil\nend\n" } },
  "missing_params" => { "crates" => SHOWN, "write" => { "config/initializers/odd.rb" => "class ActionController::Parameters\n  def method_missing(name, ...) = nil\nend\n" } },
  "hash_text" => { "crates" => SHOWN.sub("to_i", "to_s"), "write" => { "config/initializers/odd.rb" => "class Hash\n  def to_s = nil\nend\n" } },
  "far_name" => { "crates" => SHOWN, "write" => { "app/models/names.rb" => "module Names\n  ALL = %i[to_i].freeze\nend\n", "app/models/late.rb" => "class Late\n  def self.go = Names::ALL.each { |name| Array.define_method(name) { nil } }\nend\n" } },
  "own_reader" => { "crates" => ASKED, "write" => { "app/models/odd.rb" => ODD, "app/models/later.rb" => JOB, "app/models/search.rb" => SEARCH.sub("READER", "attr_reader :params") }, "target" => "Search#item" },
  "reader_above" => { "crates" => ASKED, "write" => { "app/models/odd.rb" => ODD, "app/models/later.rb" => JOB, "app/models/asks.rb" => "class Asks\n  attr_reader :params\nend\n", "app/models/search.rb" => SEARCH.sub("READER", "").sub("class Search", "class Search < Asks") }, "target" => "Search#item" },
  "reader_mixed" => { "crates" => ASKED, "write" => { "app/models/odd.rb" => ODD, "app/models/later.rb" => JOB, "app/models/asks.rb" => "module Asks\n  def params = @params\nend\n", "app/models/search.rb" => SEARCH.sub("READER", "include Asks") }, "target" => "Search#item" },
  "of_a_struct" => { "crates" => ASKED, "write" => { "app/models/odd.rb" => ODD, "app/models/later.rb" => JOB, "app/models/search.rb" => "Search = Struct.new(:params) do\n  def item = params[:item].to_i\nend\n" }, "target" => "Search#item" },
  "delegated" => { "crates" => ASKED.sub("Search.new(params)", "Search.new(Asks.new(params))"), "write" => { "app/models/odd.rb" => ODD, "app/models/later.rb" => JOB.sub("Search.new(ActionController::Parameters.new(item: Odd.new))", "Search.new(Asks.new(ActionController::Parameters.new(item: Odd.new)))"), "app/models/asks.rb" => "class Asks\n  attr_reader :params\n  def initialize(params)\n    @params = params\n  end\nend\n", "app/models/search.rb" => "class Search\n  delegate :params, to: :@asks\n  def initialize(asks)\n    @asks = asks\n  end\n\n  def item = params[:item].to_i\nend\n" }, "target" => "Search#item" },
  "own_controller" => { "crates" => SHOWN, "write" => { "app/models/odd.rb" => ODD, "app/models/later.rb" => "class Later\n  def go = CratesController.new.tap { |one| one.params = { item: Odd.new } }.send(:item)\nend\n" } },
  "set_in_a_test" => { "crates" => SHOWN, "write" => { "app/models/odd.rb" => ODD, "app/models/later.rb" => "class Later\n  def go = CratesController.new.tap { |one| one.request = ActionDispatch::Request.new(\"action_dispatch.request.parameters\" => { item: Odd.new }) }.send(:item)\nend\n" } }
}.freeze
only = ENV.fetch("ONLY", "right")
spec = FORMS.fetch(only)
SHOP = {
  "config" => "Sigfactory.infer_types = true\n",
  "write" => { "app/controllers/crates_controller.rb" => spec["crates"] }.merge(spec["write"] || {}),
  "insert" => [["config/application.rb", "require \"action_mailer/railtie\"", "require \"action_controller/railtie\"\n"]]
}.freeze
CASES = [[only, nil, only == "right" ? "0" : "nil", spec["target"] || "CratesController#item"]].freeze
