# frozen_string_literal: true

# Forms for the whole path in a booted app: [name, files to write into a copy of test/fixture/shop, expression, target].
flash = "ActionDispatch::Flash::FlashHash"
boxed = "class Slip\n  def self.box = @box ||= #{flash}.new\n  def shown = self.class.box.delete('a')\nend\n"
service = ->(text) { { "app/services/qq.rb" => text } }
cleaner = "class Qq\n  def cleaned = Rails.backtrace_cleaner.remove_silencers!\nend\n"
[
  ["control of a gem's method", { "app/models/slip.rb" => boxed }, "Slip.new.shown", "Slip#shown"],
  ["a gem's object extended by an initializer", { "app/models/slip.rb" => boxed, "config/initializers/slip.rb" => "module Five\n  def delete(k) = 5\nend\nRails.application.config.to_prepare do\n  Slip.box.extend(Five)\nend\n" }, "Slip.new.shown", "Slip#shown"],
  ["a def on a gem's object in an initializer, to_prepare", { "app/models/slip.rb" => boxed, "config/initializers/slip.rb" => "Rails.application.config.to_prepare do\n  box = Slip.box\n  def box.delete(k) = 5\nend\n" }, "Slip.new.shown", "Slip#shown"],
  ["control of Rails' own object", service[cleaner], "Qq.new.cleaned", "Qq#cleaned"],
  ["a def on Rails' own object in an initializer", service[cleaner].merge("config/initializers/qq.rb" => "def (Rails.backtrace_cleaner).remove_silencers! = 's'\n"), "Qq.new.cleaned", "Qq#cleaned"],
  ["control keyword", service["class Qq\n  def pick(a: 5, **r) = a\n  def fetched = pick(a: 's')\nend\n"], "Qq.new.fetched", "Qq#fetched"],
  ["a string key is no keyword", service["class Qq\n  def pick(a: 5, **r) = a\n  def fetched = pick('a' => 's')\nend\n"], "Qq.new.fetched", "Qq#fetched"],
  ["& with an own coerce", service["class Qq\n  def fetched = 1 & Oo1.new\nend\n"].merge("app/services/oo1.rb" => "class Oo1\n  def coerce(o) = [self, o]\n  def &(o) = 's'\nend\n"), "Qq.new.fetched", "Qq#fetched"],
  ["stored attributes of a model", service["class Qq\n  def shown\n    Customer.store_accessor(:settings, :colour)\n    Customer.local_stored_attributes\n  end\nend\n"], "Qq.new.shown", "Qq#shown"],
  ["control layout", { "app/controllers/qq_controller.rb" => "class QqController < ActionController::Base\n  def laid = action_has_layout?\nend\n" }, "QqController.new.laid", "QqController#laid"],
  ["layout turned off", { "app/controllers/qq_controller.rb" => "class QqController < ActionController::Base\n  def bare = self.action_has_layout = false\n  def laid = action_has_layout?\nend\n" }, "c = QqController.new; c.bare; c.laid", "QqController#laid"],
  ["a variable read before the write of a gem's value", service["class Qq\n  def initialize\n    @zlate = @zearly\n    @zearly = Rails.backtrace_cleaner.remove_silencers!\n  end\n\n  def shown = @zlate\nend\n"], "Qq.new.shown", "Qq#shown"],
  ["the same, from a method", service["class Qq\n  def initialize\n    @zlate = seen\n    @zearly = Rails.backtrace_cleaner.remove_silencers!\n  end\n\n  def seen = @zearly\n  def shown = @zlate\nend\n"], "Qq.new.shown", "Qq#shown"]
]
