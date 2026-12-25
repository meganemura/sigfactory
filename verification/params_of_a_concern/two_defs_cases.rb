# frozen_string_literal: true

# Two concerns have a private method of one name. The one of HasGood reads params[:id] and its own callback runs it for `show`
# alone. Each form lets the second def lead to the first in a place with no id. FORM names one; "right" must be typed.
require "json"
GOOD = "module HasGood\n  extend ActiveSupport::Concern\n\n  included do\n    before_action :set_good, only: :show\n  end\n\n  private\n\n  def set_good = keep_good(params[:id])\n\n  def keep_good(id) = id\nend\n"
WARE = ->(body, head = "before_action :set_good") { "module HasWare\n  extend ActiveSupport::Concern\n\n  included do\n    #{head}\n  end\n\n  private\n\n#{body.gsub(/^(?=.)/, "  ")}\nend\n" }
PLAIN = WARE.("def set_good = keep_ware(params[:id])\n\ndef keep_ware(id) = id")
GOODS = ->(more = "") { "class GoodsController < ActionController::Base\n  include HasGood\n#{more}  skip_forgery_protection\n\n  def show = head(:ok)\n\n  def create = head(:ok)\nend\n" }
FORMS = {
  "right" => {},
  "alias" => { "app/controllers/concerns/has_ware.rb" => WARE.("def set_good = super\nalias load_ware set_good", "before_action :load_ware"), "app/controllers/goods_controller.rb" => GOODS.("  include HasWare\n") },
  "alias_method" => { "app/controllers/concerns/has_ware.rb" => WARE.("def set_good = super\nalias_method :load_ware, :set_good", "before_action :load_ware"), "app/controllers/goods_controller.rb" => GOODS.("  include HasWare\n") },
  "own_super" => { "app/controllers/goods_controller.rb" => GOODS.("  before_action { set_good if action_name == \"create\" }\n").sub("  def show =", "  private def set_good = super\n\n  def show =") },
  "conditional" => { "app/controllers/concerns/has_ware.rb" => WARE.("def set_good = super", "before_action :set_good, if: -> { true }"), "app/controllers/goods_controller.rb" => GOODS.("  include HasWare\n") },
  "around" => { "app/controllers/concerns/has_ware.rb" => WARE.("def set_good(*) = super()", "after_action :set_good"), "app/controllers/goods_controller.rb" => GOODS.("  include HasWare\n") },
  "rescue_from" => { "app/controllers/concerns/has_ware.rb" => WARE.("def set_good(*) = super()", "rescue_from ArgumentError, with: :set_good"), "app/controllers/goods_controller.rb" => GOODS.("  include HasWare\n") },
  "rescue_from_word" => { "app/controllers/concerns/has_ware.rb" => WARE.("def set_good(*) = super()", "rescue_from ArgumentError, with: \"set_good\""), "app/controllers/goods_controller.rb" => GOODS.("  include HasWare\n") },
  "layout" => { "app/controllers/concerns/has_ware.rb" => WARE.("def set_good(*) = super()", "layout :set_good"), "app/controllers/goods_controller.rb" => GOODS.("  include HasWare\n") },
  "helper_method" => { "app/controllers/concerns/has_ware.rb" => WARE.("def set_good(*) = super()", "helper_method :set_good"), "app/controllers/goods_controller.rb" => GOODS.("  include HasWare\n") },
  "mailer" => { "app/mailers/good_mailer.rb" => "class GoodMailer < ActionMailer::Base\n  include HasGood\n  def show = mail(to: \"a@b.c\", body: \"1\")\nend\n" },
  "job_params" => { "app/models/good_reader.rb" => "class GoodReader\n  extend ActiveModel::Callbacks\n  define_model_callbacks :action, only: :before\n  def self.before_action(*names, **) = super(*names)\n  include HasGood\n  attr_reader :params\n  def initialize = @params = {}\n  def show = run_callbacks(:action) { 1 }\nend\n" }
}.freeze
SHOP = {
  "write" => {
    "config/routes.rb" => "Rails.application.routes.draw do\n  resources :goods, only: %i[show create]\n  resources :wares, only: :create\nend\n",
    "app/controllers/wares_controller.rb" => "class WaresController < ActionController::Base\n  include HasWare\n  skip_forgery_protection\n\n  def create = head(:ok)\nend\n",
    "app/controllers/concerns/has_ware.rb" => PLAIN, "app/controllers/goods_controller.rb" => GOODS.(), "app/controllers/concerns/has_good.rb" => GOOD
  }.merge(FORMS.fetch(ENV.fetch("FORM", "right"))),
  "insert" => [["config/application.rb", "require \"action_mailer/railtie\"", "require \"action_controller/railtie\"\n"]]
}.freeze
CASES = [["two defs: #{ENV.fetch("FORM", "right")}", nil, ENV.fetch("FORM", "right") == "right" ? "\"1\"" : "nil", "HasGood#keep_good(id)"]].freeze
