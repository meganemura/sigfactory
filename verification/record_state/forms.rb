# name => [files, target, what runs]
GEMS = eval(File.read(File.join(ENV.fetch("CHECKOUT"), "test/probes/kept-values/control_shop_cases.rb"))[/"Gemfile" => ("(?:[^"\\]|\\.)*")/, 1])
CLEAN = { "Gemfile" => GEMS, "app/services/overrides/error_summary_override.rb" => "module ErrorSummary\nend\n",
  # The shop's own file mixes a module in while it runs, which keeps in? untyped.
  "app/services/shipping_quote.rb" => "# frozen_string_literal: true\n\n# Prices the delivery of a parcel: a plain class with each kind of parameter.\nclass ShippingQuote\n  RATES = { \"post\" => 300, \"courier\" => 900 }.freeze\n\n\n  attr_reader :carrier\n\n  def self.cheapest(parcel, carriers = RATES.keys)\n    carriers.map { new(parcel, _1) }.min_by { _1.price(zone: parcel.zone) }\n  end\n\n  def initialize(parcel, carrier = \"post\", express: false)\n    @parcel = parcel\n    @carrier = carrier\n    @express = express\n  end\n\n  def price(*extras, zone:, insured: false, **surcharges, &adjust)\n    base = rate(zone) + extras.sum + surcharges.values.sum + (insured ? 100 : 0)\n    adjust ? adjust.call(base) : base\n  end\n\n  private\n\n  def rate(zone) = RATES.fetch(carrier) * (zone == :abroad ? 3 : 1) * (@express ? 2 : 1)\nend\n" }.freeze
ORDER = ->(body, more = {}) { { "app/models/desk.rb" => "class Desk < ApplicationRecord\n  self.table_name = \"line_items\"\n#{body}end\n" }.merge(more) }
ASK = "  def fresh = new_record?\n  def gone = destroyed?\n  def locked = readonly?\n  def marked = marked_for_destruction?\n"
def r(body, target = "Desk#fresh", run = "Desk.new.fresh", more = {}) = [ORDER.("#{ASK}#{body}", more), target, run]
def k(body, run = "Desk.new.noted", more = {}, target = "Desk#noted") = [{ **CLEAN, "app/models/desk.rb" => body }.merge(more), target, run]
TEXT = "  def label = [1, 2].join(\",\")\n"
FORMS = {
  "record right" => r(""),
  "record before super" => r("  attr_reader :was\n  def initialize(...)\n    @was = [fresh]\n    super\n  end\n", "Desk#fresh", "Desk.new.was[0]"),
  "record with no super" => r("  def initialize(label) = @label = label\n", "Desk#fresh", "Desk.new(1).fresh"),
  "destroyed with no super" => r("  def initialize(label) = @label = label\n", "Desk#gone", "Desk.new(1).gone"),
  "marked, internals before super" => r("  attr_reader :was\n  private def init_internals\n    @was = [marked]\n    super\n  end\n", "Desk#marked", "Desk.new.was[0]"),
  "record variable removed" => r("  def forget = remove_instance_variable(:@new_record)\n", "Desk#fresh", "Desk.new.tap(&:forget).fresh"),
  "record singleton" => r("  def self.odd = new.tap { |one| def one.new_record? = 1 }\n", "Desk#fresh", "Desk.odd.fresh"),
  "record extended" => r("  def self.odd = new.extend(Shy)\n", "Desk#fresh", "Desk.odd.fresh", { "app/models/shy.rb" => "module Shy\n  def new_record? = 1\nend\n" }),
  "record below" => r("", "Desk#fresh", "Low.new.fresh", { "app/models/low.rb" => "class Low < Desk\n  def new_record? = 1\nend\n" }),
  "record below by delegate" => r("", "Desk#fresh", "Low.new.fresh", { "app/models/low.rb" => "class Low < Desk\n  delegate :new_record?, to: :rank\n  def rank = Struct.new(:new_record?).new(1)\nend\n" }),
  "record module of a list" => r("", "Desk#fresh", "Desk.new.fresh", { "config/initializers/shy.rb" => "ActiveSupport.on_load(:active_record) { include(Module.new { def new_record? = 1 }) }\n" }),
  "record module prepended" => r("", "Desk#fresh", "Desk.new.fresh", { "config/initializers/shy.rb" => "ActiveRecord::Persistence.prepend(Module.new { def new_record? = 1 })\n" }),
  "record of another allocated" => r("", "Desk#fresh", "Maker.call.fresh", { "lib/maker.rb" => "class Maker\n  def self.call = Desk.send(:allocate)\nend\n" }),
  "record of a namesake allocated" => r("", "Desk#fresh", "Maker.call.fresh", { "app/models/maker.rb" => "class Maker\n  Row = Struct.new(:id)\n  def self.call\n    one = Desk\n    one.allocate\n  end\nend\n" }),
  "record allocated by an alias" => r("", "Desk#fresh", "Maker.call.fresh", { "app/models/maker.rb" => "module Rows\n  Row = Desk\nend\nmodule Other\n  class Row\n  end\nend\nclass Maker\n  def self.call = Rows::Row.allocate\nend\n" }),
  "init_with_attributes" => r("  def self.odd = new.send(:init_with_attributes, ActiveModel::AttributeSet.new({}), nil)\n", "Desk#fresh", "Desk.odd.fresh"),
  "request right" => [{ "app/controllers/desks_controller.rb" => "class DesksController < ActionController::Base\n  private\n  def asked = request.get?\nend\n" }, "DesksController#asked", "true"],
  "request another" => [{ "app/controllers/desks_controller.rb" => "class DesksController < ActionController::Base\n  def show\n    self.request = Asked.new\n    asked\n  end\n  private\n  def asked = request.get?\nend\nclass Asked < ActionDispatch::Request\n  def initialize = super({})\n  def get? = 1\nend\n" }, "DesksController#asked", "DesksController.new.show"],
  "request extended" => [{ "app/controllers/desks_controller.rb" => "class DesksController < ActionController::Base\n  def show\n    self.request = ActionDispatch::Request.new({}).extend(Asked)\n    asked\n  end\n  private\n  def asked = request.get?\nend\nmodule Asked\n  def get? = 1\nend\n" }, "DesksController#asked", "DesksController.new.show"],
  "kept right" => k("class Desk\n#{TEXT}  def noted = label.presence\nend\n"),
  "in right" => k("class Desk\n#{TEXT}  def noted = label.in?(%w[a])\nend\n"),
  "kept of a delegator" => k("class Desk < SimpleDelegator\n  def noted = presence\nend\n", "Desk.new(1).noted"),
  "kept of a delegator elsewhere" => k("class Desk\n  def noted = Wrap.new(1).presence\nend\n", "Desk.new.noted", { "app/models/wrap.rb" => "class Wrap < SimpleDelegator\nend\n" }),
  "kept of a delegate class" => k("class Desk\n  def noted = Wrap.new(\"a\").presence\nend\n", "Desk.new.noted", { "app/models/wrap.rb" => "class Wrap < DelegateClass(String)\nend\n" }),
  "kept below" => k("class Desk\n  def noted = presence\nend\n", "Low.new.noted", { "app/models/low.rb" => "class Low < Desk\n  def presence = 1\nend\n" }),
  "kept, a struct's" => k("class Desk\n  def noted = Row.new(1).presence\nend\n", "Desk.new.noted", { "app/models/row.rb" => "Row = Struct.new(:presence)\n" }),
  "kept, delegated" => k("class Desk\n  delegate :presence, to: :rank\n  def rank = 1\n  def noted = presence\nend\n"),
  "kept, delegated below" => k("class Desk\n  def noted = presence\nend\n", "Low.new.noted", { "app/models/low.rb" => "class Low < Desk\n  delegate :presence, to: :rank\n  def rank = 1\nend\n" }),
  "kept, an attribute" => k("class Desk\n  def noted = Low.new.presence\nend\n", "Desk.new.noted", { "app/models/low.rb" => "class Low\n  include ActiveModel::Attributes\n  attribute :presence, default: 1\nend\n" }),
  "kept on one object" => k("class Desk\n  def label = [1, 2].join(\",\").tap { |one| def one.presence = 1 }\n  def noted = label.presence\nend\n"),
  "kept of the class" => k("class Desk\n  def self.presence = 1\n  def noted = Desk.presence\nend\n"),
  "kept, refined" => k("module Shy\n  refine String do\n    def presence = 1\n  end\nend\nusing Shy\nclass Desk\n#{TEXT}  def noted = label.presence\nend\n"),
  "in kept right" => k("class Desk\n#{TEXT}  def noted = label.presence_in(%w[a])\nend\n"),
  "in, a set below" => k("class Bag < Set\n  def include?(one) = 1\nend\nclass Desk\n#{TEXT}  def noted = label.in?(Bag.new)\nend\n"),
  "in, a hash's module" => k("module Shy\n  def include?(one) = 1\nend\nclass Bag < Hash\n  include Shy\n  prepend Shy\nend\nclass Desk\n#{TEXT}  def noted = label.in?(Bag.new)\nend\n"),
  "in, a list below by delegate" => k("class Bag < Array\n  delegate :include?, to: :rank\n  def rank = Rank.new\nend\nclass Rank\n  def include?(one) = 1\nend\nclass Desk\n#{TEXT}  def noted = label.in?(Bag.new)\nend\n"),
  "in, a list below"  => k("class Bag < Array\n  def include?(one) = 1\nend\nclass Desk\n#{TEXT}  def noted = label.in?(Bag.new)\nend\n"),
  "in, a list of a new class" => k("class Desk\n#{TEXT}  BAG = Class.new(Array) { define_method(:include?) { |one| 1 } }\n  def bag = BAG.new\n  def noted = label.in?(bag)\nend\n"),
  "in, on one list" => k("class Desk\n#{TEXT}  def bag = [1, 2].map { _1 }.tap { |all| def all.include?(one) = 1 }\n  def noted = label.in?(bag)\nend\n"),
  "in, a delegator of a list" => k("class Bag < SimpleDelegator\n  def include?(one) = 1\nend\nclass Desk\n#{TEXT}  def noted = label.in?(Bag.new([]))\nend\n"),
  "in, a list extended" => k("module Shy\n  def include?(one) = 1\nend\nclass Desk\n#{TEXT}  def bag = [1, 2].map { _1 }.extend(Shy)\n  def noted = label.in?(bag)\nend\n"),
  "in, own in?" => k("class Desk\n  def in?(all) = 1\n  def noted = in?([1])\nend\n"),
  "in, own cover?" => k("class Span < Range\n  def cover?(one) = 1\nend\nclass Desk\n#{TEXT}  def noted = label.in?(Span.new(\"a\", \"b\"))\nend\n"),
}.freeze
