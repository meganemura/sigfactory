# frozen_string_literal: true

# One controller, and a way from another file to the read ahead of the
# write. Each form has a shop of its own, with the line that runs it.
HELD = "class HeldController < ActionController::Base\n  include HeldZoned\n  def show = render(plain: zone_name.to_s)\nend\n"
ZONED = "module HeldZoned\n  extend ActiveSupport::Concern\n  included do\n    before_action :set_zone\n  end\n  private def set_zone\n    @zone = \"west\"\n  end\n  private def zone_name = @zone\nend\n"
GET = "HeldController.action(:show).call(Rack::MockRequest.env_for(\"/\"))"
ON = ->(one) { "#{one}.action(:show).call(Rack::MockRequest.env_for(\"/\"))" }
M = ->(text) { { "app/models/more.rb" => text } }
FAR = {
  "control" => [{}, GET],
  "new_show" => [M.("class More\n  def run = HeldController.new.show\nend\n"), "More.new.run"],
  "new_then" => [M.("class More\n  def run = HeldController.new.then { |c| c.show }\nend\n"), "More.new.run"],
  "new_then_number" => [M.("class More\n  def run = HeldController.new.then { _1.show }\nend\n"), "More.new.run"],
  "made_then" => [M.("class More\n  def make = HeldController.new\n  def run = make.then { |c| c.show }\nend\n"), "More.new.run"],
  "given_then" => [M.("class More\n  def run(one = HeldController) = one.new.then { |c| c.show }\nend\n"), "More.new.run"],
  "given_then_send" => [M.("class More\n  def run(one, name) = one.new.then { |c| c.send(name) }\nend\n"), "More.new.run(HeldController, :zone_name)"],
  "given_tap_send" => [M.("class More\n  def run(one, name) = one.tap { |c| c.send(name) }\nend\nclass Give\n  def run = More.new.run(HeldController.new, :zone_name)\nend\n"), "Give.new.run"],
  "own_tap" => [M.("class More\n  def initialize(one) = @one = one\n  def tap = yield(@one)\n  def run(name) = tap { |c| c.send(name) }\nend\nclass Give\n  def run = More.new(HeldController.new).run(:zone_name)\nend\n"), "Give.new.run"],
  "own_then_elsewhere" => [M.("class Wrap\n  def initialize(one) = @one = one\n  define_method(\"th\" + \"en\") { |&b| b.call(@one) }\nend\nclass More\n  def run(wrap, name) = wrap.then { |c| c.send(name) }\nend\nclass Give\n  def run = More.new.run(Wrap.new(HeldController.new), :zone_name)\nend\n"), "Give.new.run"],
  "send_zone" => [M.("class More\n  def run = HeldController.new.send(:zone_name)\nend\n"), "More.new.run"],
  "send_zone_text" => [M.("class More\n  def run(one) = one.new.send(\"zone_name\")\nend\n"), "More.new.run(HeldController)"],
  "map_new" => [M.("class More\n  def run = [HeldController].map(&:new).each(&:show)\nend\n"), "More.new.run"],
  "constant_text" => [M.("class More\n  def run(name) = name.constantize.new.show\nend\n"), "More.new.run(\"HeldController\")"],
  "descendants" => [M.("class More\n  def run = ActionController::Base.descendants.each { |one| one.new.show if one.name == \"HeldController\" }\nend\n"), "HeldController; More.new.run"],
  "allocate" => [M.("class More\n  def run(one) = one.allocate.show\nend\n"), "More.new.run(HeldController)"],
  "delegate" => [M.("class More\n  delegate :show, to: :one\n  def one = HeldController.new\nend\n"), "More.new.show"],
  "forwardable" => [M.("class More\n  extend Forwardable\n  def_delegator :one, :show, :run\n  def one = HeldController.new\nend\n"), "More.new.run"],
  "delegator" => [M.("class More < SimpleDelegator\n  def run = show\nend\n"), "More.new(HeldController.new).run"],
  "anonymous_skip" => [M.("class More\n  def self.small = @small ||= Class.new(HeldController) { skip_before_action :set_zone }\nend\n"), ON.("More.small")],
  "anonymous_constant" => [M.("class More\n  SMALL = Class.new(HeldController) { skip_before_action :set_zone }\nend\n"), ON.("More::SMALL")],
  "anonymous_skip_all" => [M.("class More\n  def self.small = Class.new(HeldController) do\n    prepend_before_action :zone_name\n  end\nend\n"), ON.("More.small")],
  "anonymous_reader" => [M.("class More\n  def self.small = Class.new(HeldController) do\n    prepend_before_action { zone_name }\n  end\nend\n"), ON.("More.small")],
  "late_class" => [{ "lib/late.rb" => "class HeldController\n  skip_before_action :set_zone\nend\n" }.merge(M.("class More\n  def run = require(Rails.root.join(\"lib/late.rb\"))\nend\n")), "HeldController; More.new.run; #{GET}"],
  "late_eval" => [{ "lib/late.rb" => "HeldController.class_eval { skip_before_action :set_zone }\n" }.merge(M.("class More\n  def run = require(Rails.root.join(\"lib/late.rb\"))\nend\n")), "HeldController; More.new.run; #{GET}"],
  "late_child" => [{ "lib/late.rb" => "class SmallController < HeldController\n  skip_before_action :set_zone\nend\n" }.merge(M.("class More\n  def run = require(Rails.root.join(\"lib/late.rb\"))\nend\n")), "HeldController; More.new.run; #{ON.("SmallController")}"],
  "late_concern" => [{ "lib/late.rb" => "module HeldZoned\n  private def set_zone = nil\nend\n" }.merge(M.("class More\n  def run = load(Rails.root.join(\"lib/late.rb\"))\nend\n")), "HeldController; More.new.run; #{GET}"],
  "late_prepend" => [{ "lib/late.rb" => "module Quick\n  private def set_zone = nil\nend\nHeldController.prepend(Quick)\n" }.merge(M.("class More\n  def run = load(Rails.root.join(\"lib/late.rb\"))\nend\n")), "HeldController; More.new.run; #{GET}"],
  "send_macro" => [M.("class More\n  def run(what) = HeldController.public_send(what, :set_zone, raise: false)\nend\n"), "More.new.run(:skip_before_action); #{GET}"],
  "test_child" => [{ "test/small_test.rb" => "require_relative \"test_helper\"\nclass SmallTest < ActiveSupport::TestCase\n  test \"one\" do\n    one = Class.new(HeldController) { skip_before_action :set_zone }\n    one.action(:show).call(Rack::MockRequest.env_for(\"/\"))\n  end\nend\n" }, ON.("Class.new(HeldController) { skip_before_action :set_zone }")],
  "test_send" => [{ "test/small_test.rb" => "require_relative \"test_helper\"\nclass SmallTest < ActiveSupport::TestCase\n  setup { @controller = HeldController.new }\n  test \"one\" do\n    assert_nil @controller.send(:zone_name)\n  end\nend\n" }, "HeldController.new.send(:zone_name)"],
  "rake_send" => [{ "lib/tasks/one.rake" => "task(one: :environment) { HeldController.new.send(:zone_name) }\n" }, "HeldController.new.send(:zone_name)"],
  "helper_send" => [{ "app/helpers/zone_helper.rb" => "module ZoneHelper\n  def zone_text = controller.send(:zone_name)\nend\n", "app/controllers/held_controller.rb" => HELD.sub("  def show", "  helper ZoneHelper\n  prepend_before_action { render_to_string(inline: \"<%= zone_text %>\"); self.response_body = nil }\n  def show") }, GET],
  "view_send" => [{ "app/views/held/look.html.erb" => "<%= controller.send(:zone_name) %>\n", "app/controllers/held_controller.rb" => HELD.sub("  def show", "  prepend_before_action { render_to_string(\"held/look\"); self.response_body = nil }\n  def show") }, GET],
  "object_send" => [M.("module Sent\n  def call_it(name) = send(name)\nend\nclass Object\n  include Sent\nend\nclass More\n  def run(one) = one.new.call_it(:zone_name)\nend\n"), "More.new.run(HeldController)"],
  "abstract_action" => [M.("class More\n  def run = HeldController.new.process_action(\"show\") \nend\n"), "More.new.run"],
  "reset_all" => [M.("class More\n  def run = HeldController.__callbacks = {}\nend\n"), "More.new.run; #{GET}"],
  "variable_set" => [M.("class More\n  def run(one) = one.instance_variable_set(:@zone, nil)\nend\n"), "nil"],
  "json_action" => [{ "app/controllers/held_controller.rb" => HELD.sub("  def show", "  def self.dispatch(*) = new.zone_text\n  def zone_text = zone_name\n  def show") }, "HeldController.dispatch"],
  "class_method_new" => [{ "app/controllers/held_controller.rb" => HELD.sub("  def show", "  def self.quick = new.send(:zone_name)\n  def show") }, "HeldController.quick"],
  "class_method_block" => [{ "app/controllers/held_controller.rb" => HELD.sub("  def show", "  def self.quick = new.instance_eval { zone_name }\n  def show") }, "HeldController.quick"],
  "gem_calls" => [{ "app/controllers/held_controller.rb" => HELD.sub("  def show", "  prepend_before_action { ActiveSupport::Notifications.instrument(\"a\") { nil } }\n  def show").sub("zone_name.to_s", "to_param.to_s").sub("\nend\n", "\n  private def to_param = zone_name\n  prepend_before_action { [self].to_param }\nend\n") }, GET]
}.merge({
  "given_tap_send" => [M.("class More\n  def run(one, name) = one.tap { |c| c.send(name) }\nend\n").merge("app/models/give.rb" => "class Give\n  def run = More.new.run(HeldController.new, :zone_name)\nend\n"), "Give.new.run"],
  "own_tap" => [M.("class More\n  def initialize(one) = @one = one\n  def tap = yield(@one)\n  def run(name) = tap { |c| c.send(name) }\nend\n").merge("app/models/give.rb" => "class Give\n  def run = More.new(HeldController.new).run(:zone_name)\nend\n"), "Give.new.run"],
  "own_then_elsewhere" => [M.("class More\n  def run(wrap, name) = wrap.then { |c| c.send(name) }\nend\n").merge("app/models/wrap.rb" => "class Wrap\n  def initialize(one) = @one = one\n  define_method(\"th\" + \"en\") { |&b| b.call(@one) }\nend\n", "app/models/give.rb" => "class Give\n  def run = More.new.run(Wrap.new(HeldController.new), :zone_name)\nend\n"), "Give.new.run"],
  "chain_set" => [M.("class More\n  def run = HeldController._process_action_callbacks = ActionController::Metal.new.class.then { ActiveSupport::Callbacks::CallbackChain.new(:process_action, { scope: [:kind] }) }\nend\n"), "More.new.run; #{GET}"],
  "chains_set" => [M.("class More\n  def run = HeldController.__callbacks = { process_action: ActiveSupport::Callbacks::CallbackChain.new(:process_action, { scope: [:kind] }) }\nend\n"), "More.new.run; #{GET}"],
  "ruby_calls" => [{ "app/controllers/held_controller.rb" => HELD.sub("  def show", "  prepend_before_action { [self].flatten }\n  def show").sub("zone_name.to_s", "to_ary.to_s").sub(/end\n\z/, "  private def to_ary = (zone_name; nil)\nend\n") }, GET]
}).freeze
