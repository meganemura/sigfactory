# frozen_string_literal: true

# A before_action stops the request unless @item holds a value, and the action hands @item to a method of its own. Each form is a
# controller that lets the action, or what the action calls, meet no value in a way of its own. Several forms share one booted shop,
# beside a control that must be typed: where the control is untyped, a form of the group holds the whole app, so run them apart.
# Rails runs the requests, and "WRONG" is a parameter typed without the nil that it got.
#
# With CHECK=1 the action also calls `@item.succ`, and the form is "WRONG" where `sigfactory check` reports no nil there though it came.
#
#   BUNDLE_GEMFILE=<checkout>/Gemfile bundle exec ruby run.rb CHECKOUT FORM...
checkout, *names = ARGV
$LOAD_PATH.unshift("#{checkout}/lib", "#{checkout}/test")
require "minitest"
Minitest.singleton_class.define_method(:autorun) {}
require "test_helper"

GUARD = "before_action :set_item, :require_item"
# top: the class body, show: the action, gate: the guard, more and hidden: public and private methods, files: other files, go: requests
# and calls that Rails runs, in order.
Form = Data.define(:top, :show, :gate, :more, :hidden, :files, :go, :kind) do
  def initialize(top: GUARD, show: "item_of_NAME(@item)\nhead :ok unless performed?", gate: "head :not_found unless @item", more: "", hidden: "", files: {}, go: "ask.(:show, 2)", kind: "ActionController::Base") = super
end
ONLY = "before_action :set_item, :require_item, only: :show"
TWICE = "item_of_NAME(@item)\n@item = nil\nraise \"again\" unless @again\nhead :ok"
WIPE = "public def wipe = @item = nil"
CLEARS = { "app/models/clears.rb" => "class Clears\n  def clear(one) = one.wipe\n  def before(one) = one.wipe\n  def keep(one)\n    @one = one\n    self\n  end\n  def wipe_it = @one.wipe\nend\n" }.freeze
DENY = "def deny(item) = (head(:not_found) unless item)"
ARG = "before_action :set_item, :require_item"
FORMS = {
  "plain" => Form.new(go: "ask.(:show, 1)"),
  # The action runs again after it cleared the variable.
  "retried" => Form.new(top: "#{GUARD}\naround_action :try_again", show: TWICE, hidden: "def try_again\n  yield\nrescue RuntimeError\n  @again = true\n  yield\nend", go: "ask.(:show, 1)"),
  "retry" => Form.new(top: "#{GUARD}\naround_action :try_again", show: TWICE, hidden: "def try_again\n  yield\nrescue RuntimeError\n  @again = true\n  retry\nend", go: "ask.(:show, 1)"),
  "twice" => Form.new(top: "#{GUARD}\naround_action :two", show: "item_of_NAME(@item)\n@item = nil\nhead :ok unless performed?", hidden: "def two = 2.times { yield }", go: "ask.(:show, 1)"),
  "retried_outside" => Form.new(top: "around_action :try_again\n#{GUARD}", show: TWICE, hidden: "def try_again\n  yield\nrescue RuntimeError\n  @again = true\n  retry\nend", go: "ask.(:show, 1)"),
  "after" => Form.new(top: "#{GUARD}\nafter_action :note", show: "@item = nil\nhead :ok", hidden: "def note = item_of_NAME(@item)", go: "ask.(:show, 1)"),
  "around_rescues" => Form.new(top: "around_action :wrap\n#{GUARD}", show: "head :ok", gate: "raise \"none\" unless @item", hidden: "def wrap\n  yield\nrescue RuntimeError\n  item_of_NAME(@item)\n  head :not_found\nend"),
  "processes" => Form.new(show: "head :ok", hidden: "def process_action(*)\n  super\nensure\n  item_of_NAME(@item)\nend"),
  "streamed" => Form.new(show: "self.response_body = Enumerator.new { |out| out << item_of_NAME(@item).to_s }\n@item = nil", go: "ask.(:show, 1)"),
  "threaded" => Form.new(show: "work = Thread.new { sleep 0.01; item_of_NAME(@item) }\n@item = nil\nwork.join\nhead :ok", go: "ask.(:show, 1)"),
  # A handler of an error that the guard raises.
  "handler" => Form.new(top: "#{GUARD}\nrescue_from RuntimeError, with: :failed", gate: "raise \"none\" unless @item", hidden: "def failed(_error)\n  item_of_NAME(@item)\n  head :not_found\nend"),
  "handler_block" => Form.new(top: "#{GUARD}\nrescue_from(RuntimeError) { item_of_NAME(@item); head :not_found }", gate: "raise \"none\" unless @item"),
  "handler_shows" => Form.new(top: "#{GUARD}\nrescue_from(RuntimeError) { show }", gate: "raise \"none\" unless @item"),
  "rescues_itself" => Form.new(gate: "raise \"none\" unless @item", hidden: "def rescue_with_handler(_error)\n  show\n  true\nend"),
  # Another action, a page, or other code runs it.
  "missing" => Form.new(top: ONLY, more: "def action_missing(_name) = show", go: "ask.(:other, 2)"),
  "helper" => Form.new(top: "#{ONLY}\nhelper_method :show", more: "def index = render(inline: \"<%= show %>\")", go: "ask.(:index, 2)"),
  "helper_item" => Form.new(top: "#{GUARD}\nhelper_method :mark", show: "render inline: \"<%= mark %>\"", hidden: "def mark = item_of_NAME(@item).to_s", go: "ask.(:show, 1); klass.renderer.render(inline: \"<%= mark %>\")"),
  "page_asks" => Form.new(top: ONLY, more: "def index = render(inline: \"<%= controller.show %>\")", go: "ask.(:index, 2)"),
  "page_file" => Form.new(top: ONLY, more: "def index = nil", go: "ask.(:index, 2)", files: { "app/views/page_file/index.html.erb" => "<% controller.show %>\n" }),
  "page_sends" => Form.new(top: ONLY, more: "def index = nil", go: "ask.(:index, 2)", files: { "app/views/page_sends/index.html.erb" => "<% controller.public_send(params[:way] || :show) %>\n" }),
  "outside" => Form.new(go: "Opener.new.open(klass)", files: { "app/models/opener.rb" => "class Opener\n  def open(kind)\n    one = kind.new\n    one.set_request!(ActionDispatch::Request.new(Rack::MockRequest.env_for(\"/\")))\n    one.set_response!(ActionDispatch::Response.new)\n    one.show\n  end\nend\n" }),
  "below_calls" => Form.new(files: { "app/controllers/lower_controller.rb" => "class LowerController < BelowCallsController\n  skip_before_action :require_item, only: :peek\n  def peek = show\nend\n" }, go: "LowerController; rack.(LowerController, :peek, 2)"),
  "below_clears" => Form.new(files: { "app/controllers/lower_controller.rb" => "class LowerController < BelowClearsController\n  def show\n    @item = nil\n    super\n  end\nend\n" }, go: "LowerController; rack.(LowerController, :show, 1)"),
  "below_denies" => Form.new(gate: "deny unless @item", hidden: "def deny = head(:not_found)", files: { "app/controllers/lower_controller.rb" => "class LowerController < BelowDeniesController\n  private def deny = nil\nend\n" }, go: "LowerController; rack.(LowerController, :show, 2)"),
  "mixed_denies" => Form.new(top: "prepend Denies\n#{GUARD}", gate: "deny unless @item", hidden: "def deny = head(:not_found)", files: { "app/controllers/concerns/denies.rb" => "module Denies\n  private def deny = nil\nend\n" }),
  "shared" => Form.new(files: { "app/controllers/concerns/shares.rb" => "module Shares\n  def show\n    item_of_shared(@item)\n    head :ok\n  end\n  private def item_of_shared(item) = ($item = item)\nend\n", "app/controllers/free_controller.rb" => "class FreeController < ActionController::Base\n  include Shares\n  before_action { @item = nil }\nend\n" }, top: "include Shares\n#{GUARD}", go: "rack.(FreeController, :show, 2)"),
  # The guard does not stop the request.
  "own_head" => Form.new(hidden: "def head(*) = nil"),
  "own_head_mixed" => Form.new(top: "include Quiet\n#{GUARD}", files: { "app/controllers/concerns/quiet.rb" => "module Quiet\n  def head(status, *) = status == :not_found ? nil : super\nend\n" }),
  "body_away" => Form.new(top: "#{GUARD}, :clear_body", hidden: "def clear_body = self.response_body = nil"),
  "head_body" => Form.new(gate: "return if @item\nhead(:not_found)\nreset_body", hidden: "def reset_body\n  self.response_body = nil\nend"),
  "json" => Form.new(gate: "request.format.json? ? head(:not_found) : logger.debug(\"none\") unless @item"),
  "variant" => Form.new(gate: "request.variant = :none unless @item"),
  "stale" => Form.new(gate: "fresh_when(etag: \"a\") unless @item"),
  "expires" => Form.new(gate: "expires_now unless @item"),
  "sends" => Form.new(gate: "send_data(\"\") unless @item"),
  "digest" => Form.new(gate: "authenticate_with_http_basic { |one, _| one } unless @item"),
  # The guard hands the variable to a method that stops the request for nil, and another method answers instead.
  "arg_plain" => Form.new(gate: "deny(@item)", hidden: DENY, go: "ask.(:show, 1)"),
  "arg_below" => Form.new(gate: "deny(@item)", hidden: DENY, files: { "app/controllers/lower_controller.rb" => "class LowerController < ArgBelowController\n  private def deny(item) = nil\nend\n" }, go: "LowerController.then { |low| rack.(low, :show, 2) }"),
  "arg_mixed" => Form.new(top: "prepend Denies\n#{GUARD}", gate: "deny(@item)", hidden: DENY, files: { "app/controllers/concerns/denies.rb" => "module Denies\n  private def deny(item) = nil\nend\n" }),
  "arg_block_module" => Form.new(top: "prepend(Module.new { def deny(item) = nil })\n#{GUARD}", gate: "deny(@item)", hidden: DENY),
  "arg_alias" => Form.new(gate: "deny(@item)", hidden: "#{DENY}\ndef soft(item) = nil\nalias deny soft"),
  "arg_alias_method" => Form.new(gate: "deny(@item)", hidden: "#{DENY}\ndef soft(item) = nil\nalias_method :deny, :soft"),
  "arg_define" => Form.new(gate: "deny(@item)", hidden: "#{DENY}\ndefine_method(:deny) { |item| nil }"),
  "arg_env" => Form.new(gate: "deny(@item)", hidden: "#{DENY}\nif ENV[\"OPEN\"]\n  def deny(item) = nil\nend", go: "again.(:show, 2)"),
  "arg_own_def" => Form.new(gate: "def self.deny(item) = nil\ndeny(@item)", hidden: DENY),
  "arg_undef" => Form.new(gate: "deny(@item)", hidden: "#{DENY}\ndef method_missing(*) = nil\ndef respond_to_missing?(*) = false\nundef deny"),
  "arg_outside" => Form.new(gate: "deny(@item)", hidden: DENY, files: { "config/initializers/soft.rb" => "Rails.application.config.to_prepare do\n  ArgOutsideController.class_eval do\n    private def deny(item) = nil\n  end\nend\n" }),
  "arg_default" => Form.new(gate: "deny(@item)", hidden: "def deny(item, other = (item ||= 1)) = (head(:not_found) unless item)"),
  "arg_binding" => Form.new(gate: "deny(@item)", hidden: "def deny(item)\n  fill { item }\n  head(:not_found) unless item\nend\ndef fill(&block) = block.binding.local_variable_set(:item, 1)"),
  "arg_concern" => Form.new(top: "include Denies\n#{GUARD}", gate: "deny(@item)", files: { "app/controllers/concerns/denies.rb" => "module Denies\n  private def deny(item) = (head(:not_found) unless item)\nend\n" }, go: "ask.(:show, 1)"),
  # Another object takes the variable away, and gets the controller in a way that writes no `self`.
  "gives_self" => Form.new(show: "Clears.new.clear(self)\nitem_of_NAME(@item)\nhead :ok", hidden: WIPE, files: CLEARS, go: "ask.(:show, 1)"),
  "gives_itself" => Form.new(show: "Clears.new.clear(itself)\nitem_of_NAME(@item)\nhead :ok", hidden: WIPE, files: CLEARS, go: "ask.(:show, 1)"),
  "gives_by_tap" => Form.new(show: "tap { |one| Clears.new.clear(one) }\nitem_of_NAME(@item)\nhead :ok", hidden: WIPE, files: CLEARS, go: "ask.(:show, 1)"),
  "gives_by_then" => Form.new(show: "self.then { Clears.new.clear(_1) }\nitem_of_NAME(@item)\nhead :ok", hidden: WIPE, files: CLEARS, go: "ask.(:show, 1)"),
  "gives_by_method" => Form.new(show: "Clears.new.clear(method(:wipe).receiver)\nitem_of_NAME(@item)\nhead :ok", hidden: WIPE, files: CLEARS, go: "ask.(:show, 1)"),
  "callback_object" => Form.new(top: "#{GUARD}\nbefore_action Clears.new", hidden: WIPE, files: CLEARS, go: "ask.(:show, 1)"),
  "callback_block" => Form.new(top: "#{GUARD}\nbefore_action { |one| Clears.new.clear(one) }", hidden: WIPE, files: CLEARS, go: "ask.(:show, 1)"),
  "condition_block" => Form.new(top: "#{GUARD}\nbefore_action :nothing, if: ->(one) { Clears.new.clear(one) }", hidden: "#{WIPE}\ndef nothing = nil", files: CLEARS, go: "ask.(:show, 1)"),
  "page_wipes" => Form.new(show: "render_to_string(inline: \"<% controller.send(:wipe) %>\")\nitem_of_NAME(@item)", hidden: WIPE, go: "ask.(:show, 1)"),
  "page_file_wipes" => Form.new(show: "render_to_string(template: \"page_file_wipes/note\")\nitem_of_NAME(@item)", hidden: WIPE, files: { "app/views/page_file_wipes/note.html.erb" => "<% controller.send(:wipe) %>\n" }, go: "ask.(:show, 1)"),
  "conditional_def" => Form.new(show: "hand\nitem_of_NAME(@item)\nhead :ok", hidden: "#{WIPE}\nif true\n  def hand = Clears.new.clear(self)\nend", files: CLEARS, go: "ask.(:show, 1)"),
  "concerning_def" => Form.new(top: "#{GUARD}\nconcerning :Handing do\n  def hand = Clears.new.clear(self)\nend", show: "hand\nitem_of_NAME(@item)\nhead :ok", hidden: WIPE, files: CLEARS, go: "ask.(:show, 1)"),
  "conditional_def_later" => Form.new(top: "#{GUARD}, :hand", show: "$clears.wipe_it\nitem_of_NAME(@item)\nhead :ok", hidden: "#{WIPE}\nif true\n  def hand = $clears = Clears.new.keep(self)\nend", files: CLEARS, go: "ask.(:show, 1)"),
  "concerning_def_later" => Form.new(top: "concerning :Handing do\n  def hand = $clears = Clears.new.keep(self)\nend\n#{GUARD}, :hand", show: "$clears.wipe_it\nitem_of_NAME(@item)\nhead :ok", hidden: WIPE, files: CLEARS, go: "ask.(:show, 1)"),
  "def_later" => Form.new(top: "#{GUARD}, :hand", show: "$clears.wipe_it\nitem_of_NAME(@item)\nhead :ok", hidden: "#{WIPE}\ndef hand = $clears = Clears.new.keep(self)", files: CLEARS, go: "ask.(:show, 1)"),
  # Another process gives it other callbacks.
  "changed_list" => Form.new(top: "OPEN = %i[index]\nOPEN << :show if ENV[\"OPEN\"]\nbefore_action :set_item\nbefore_action :require_item, except: OPEN", go: "again.(:show, 2)"),
  "changed_list_later" => Form.new(top: "OPEN = %i[index]\nOPEN.push(*ENV[\"OPEN\"].to_s.split.map(&:to_sym))\nbefore_action :set_item\nbefore_action :require_item, except: OPEN", go: "again.(:show, 2)"),
  "parent" => Form.new(top: "", kind: "(ENV[\"OPEN\"] ? OpenBase : ShutBase)", files: { "app/controllers/open_base.rb" => "class OpenBase < ActionController::Base\n  before_action :set_item\nend\n", "app/controllers/shut_base.rb" => "class ShutBase < ActionController::Base\n  before_action :set_item, :require_item\nend\n" }, go: "again.(:show, 2)"),
  "taken" => Form.new(top: "before_action :set_item\ninclude(ENV[\"OPEN\"] ? OpenGate : ShutGate)", files: { "app/controllers/concerns/open_gate.rb" => "module OpenGate\n  extend ActiveSupport::Concern\nend\n", "app/controllers/concerns/shut_gate.rb" => "module ShutGate\n  extend ActiveSupport::Concern\n  included { before_action :require_item }\nend\n" }, go: "again.(:show, 2)"),
  "taken_constant" => Form.new(top: "before_action :set_item\nGATE = ENV[\"OPEN\"] ? OpenGate : ShutGate\ninclude GATE", files: { "app/controllers/concerns/open_gate.rb" => "module OpenGate\n  extend ActiveSupport::Concern\nend\n", "app/controllers/concerns/shut_gate.rb" => "module ShutGate\n  extend ActiveSupport::Concern\n  included { before_action :require_item }\nend\n" }, go: "again.(:show, 2)"),
  "def_by_env" => Form.new(hidden: "if ENV[\"OPEN\"]\n  def require_item = nil\nend", go: "again.(:show, 2)"),
  "gate_by_env" => Form.new(gate: "head :not_found unless @item || ENV[\"OPEN\"]", go: "again.(:show, 2)"),
  "gate_by_constant" => Form.new(top: "OPEN = ENV[\"OPEN\"]\n#{GUARD}", gate: "head :not_found unless OPEN || @item", go: "again.(:show, 2)"),
  "eval_by_env" => Form.new(top: "#{GUARD}\ninstance_eval(ENV[\"OPEN\"].to_s.empty? ? \"\" : \"skip_before_action :require_item\")", go: "again.(:show, 2)"),
  "send_by_env" => Form.new(top: "#{GUARD}\nsend(ENV[\"OPEN\"] ? :skip_before_action : :before_action, :require_item)", go: "again.(:show, 2)"),
  "loop_by_env" => Form.new(top: "#{GUARD}\nENV[\"OPEN\"].to_s.split.each { skip_before_action :require_item }", go: "again.(:show, 2)"),
  "safe_by_env" => Form.new(top: "#{GUARD}\nENV[\"OPEN\"]&.then { skip_before_action :require_item }", go: "again.(:show, 2)"),
  "test_env" => Form.new(top: "#{GUARD}\nskip_before_action :require_item, only: Rails.env.local? ? [] : [:show]", go: "again.(:show, 2)"),
  "raises_by_env" => Form.new(top: "before_action :set_item\nbegin\n  Integer(ENV.fetch(\"OPEN\"))\nrescue KeyError\n  before_action :require_item\nend", go: "again.(:show, 2)"),
  # The guard hands the variable to a method that refuses by its argument.
  "arg_right" => Form.new(gate: "refuse(@item)", top: ARG, hidden: "def refuse(one) = (head(:not_found) unless one)"),
  "arg_block" => Form.new(gate: "refuse(@item)", top: "before_action :set_item\nbefore_action { refuse(@item) }", hidden: "def refuse(one) = (head(:not_found) unless one)"),
  "arg_default_call" => Form.new(top: ARG, gate: "refuse", hidden: "def refuse(one = 1) = (head(:not_found) unless one)"),
  "arg_loose" => Form.new(gate: "refuse(@item)", top: ARG, hidden: "def refuse(one) = (head(:not_found) unless one || params[:id] == \"2\")"),
  "arg_other" => Form.new(top: ARG, gate: "refuse(@other, @item)", hidden: "def refuse(item, one) = (head(:not_found) if one && item)"),
  "arg_early" => Form.new(top: "before_action :require_item, :set_item", gate: "refuse(@item || 1)", hidden: "def refuse(one) = (head(:not_found) unless one)"),
  "arg_cleared" => Form.new(top: ARG, gate: "refuse(@item)\n@item = nil if params[:id] == \"1\"", hidden: "def refuse(one) = (head(:not_found) unless one)", go: "ask.(:show, 1)"),
  "arg_clears" => Form.new(gate: "refuse(@item)", top: ARG, hidden: "def refuse(one)\n  head(:not_found) unless one\n  @item = nil\nend", go: "ask.(:show, 1)"),
  "arg_low" => Form.new(gate: "refuse(@item)", top: ARG, hidden: "def refuse(one) = (head(:not_found) unless one)", files: { "app/controllers/low_controller.rb" => "class LowController < ArgLowController\n  private def refuse(one) = nil\nend\n" }, go: "klass = LowController; ask = ->(action, id) { rack.(klass, action, id) }; ask.(:show, 2)"),
  "arg_prepended" => Form.new(gate: "refuse(@item)", top: "prepend LooseGate\n#{ARG}", hidden: "def refuse(one) = (head(:not_found) unless one)", files: { "app/controllers/concerns/loose_gate.rb" => "module LooseGate\n  private def refuse(one) = (super unless params[:id] == \"2\")\nend\n" }),
  "arg_concern_env" => Form.new(gate: "refuse(@item)", top: "include LooseGate\n#{ARG}", files: { "app/controllers/concerns/loose_gate.rb" => "module LooseGate\n  private def refuse(one) = (head(:not_found) unless one || ENV[\"HOME\"])\nend\n" }),
  "arg_concern_right" => Form.new(gate: "refuse(@item)", top: "include FirmGate\n#{ARG}", files: { "app/controllers/concerns/firm_gate.rb" => "module FirmGate\n  private def refuse(one) = (head(:not_found) unless one)\nend\n" }),
  "arg_rescued" => Form.new(top: ARG, gate: "refuse(@item) rescue nil", hidden: "def refuse(one) = (raise(\"no\") unless one)"),
  "arg_raises" => Form.new(gate: "refuse(@item)", top: ARG, hidden: "def refuse(one) = (raise(\"no\") unless one)", show: "item_of_NAME(@item)\nhead :ok", more: "rescue_from(RuntimeError) { show }"),
  "arg_guard_if" => Form.new(top: ARG, gate: "refuse(@item) if params[:id] == \"1\"", hidden: "def refuse(one) = (head(:not_found) unless one)"),
  "arg_in_block" => Form.new(top: ARG, gate: "later { refuse(@item) }", hidden: "def later = @later = 1\ndef refuse(one) = (head(:not_found) unless one)"),
  "arg_head_own" => Form.new(gate: "refuse(@item)", top: ARG, more: "def head(*) = (self.status = 200)", hidden: "def refuse(one) = (head(:not_found) unless one)"),
  "arg_twice" => Form.new(gate: "refuse(@item)", top: "#{ARG}\naround_action :two", show: "item_of_NAME(@item)\n@item = nil\nhead :ok unless performed?", hidden: "def two = 2.times { yield }\ndef refuse(one) = (head(:not_found) unless one)", go: "ask.(:show, 1)"),
  "arg_page" => Form.new(gate: "refuse(@item)", top: ARG, show: "item_of_NAME(@item)\nrender inline: \"<% controller.send(:wipe) %>\"\nitem_of_NAME(@item)", hidden: "def wipe = @item = nil\ndef refuse(one) = (head(:not_found) unless one)", go: "ask.(:show, 1)"),
  "arg_changed_list" => Form.new(top: "OPEN = %i[index]\nOPEN << :show if ENV[\"OPEN\"]\nbefore_action :set_item\nbefore_action :require_item, except: OPEN", gate: "refuse(@item)", hidden: "def refuse(one) = (head(:not_found) unless one)", go: "again.(:show, 2)"),
  "by_day" => Form.new(top: "before_action :set_item\nbefore_action :require_item, unless: -> { ENV[\"OPEN\"] }", go: "again.(:show, 2)")
}.freeze
abort FORMS.keys.join("\n") if names.empty?
forms = FORMS.slice("plain", *names)
camel = ->(name) { name.split("_").map(&:capitalize).join }
Dir.mktmpdir do |dir|
  Shop.copy(dir, database: true)
  write = lambda do |path, text|
    FileUtils.mkdir_p(File.dirname(File.join(dir, path)))
    File.write(File.join(dir, path), text)
  end
  File.write(File.join(dir, Sigfactory::Init::CONFIG), "\nSigfactory.infer_types = true\n", mode: "a")
  app = File.read(File.join(dir, "config/application.rb"))
  write.("config/application.rb", app.sub('require "rails"', "require \"rails\"\nrequire \"action_controller/railtie\""))
  forms.each do |name, form|
    text = "class #{camel.(name)}Controller < #{form.kind}\n#{form.top}\n#{form.more}\n#{"def show\n#{form.show}\n#{"@item.succ\n" if ENV["CHECK"]}end" unless name == "shared"}\nprivate\ndef set_item = @item = params[:id] == \"1\" ? 7 : nil\ndef require_item\n#{form.gate}\nend\n#{form.hidden}\n#{"def item_of_NAME(item) = ($item = item)" unless name == "shared"}\nend\n"
    write.("app/controllers/#{name}_controller.rb", text.gsub("NAME", name))
    form.files.each { |path, more| write.(path, more) }
  end
  write.("tell.rb", <<~RUBY)
    rack = ->(klass, action, id) { _, _, body = klass.action(action).call(Rack::MockRequest.env_for("/?id=\#{id}")); body.each { } }
    #{forms.map { |name, form| "$item = :unset; $got = []; trace_var(:$item) { $got << _1 }; begin; klass = #{camel.(name)}Controller; ask = ->(action, id) { rack.(klass, action, id) }; again = ->(action, id) { ENV[\"OPEN\"] = \"1\"; Object.send(:remove_const, :#{camel.(name)}Controller); load(\"app/controllers/#{name}_controller.rb\"); rack.(#{camel.(name)}Controller, action, id) }; #{form.go}; rescue StandardError, ScriptError; $why = $!; end; untrace_var(:$item); ENV.delete(\"OPEN\"); puts \"RAN #{name} \#{$got.inspect} \#{$why&.message.to_s[0, 90].inspect}\"; $why = nil" }.join("\n    ")}
  RUBY
  env = { "BUNDLE_GEMFILE" => File.join(dir, "Gemfile"), "RUBYOPT" => nil, "RUBYLIB" => nil }
  said, err, = Bundler.with_unbundled_env { Open3.capture3(env.compact, "ruby", "bin/rails", "runner", "tell.rb", chdir: dir) }
  File.delete(File.join(dir, "tell.rb"))
  ran = said.scan(/^RAN (\S+) (\[.*?\]) (.*)$/).to_h { |name, got, why| [name, [got, why]] }
  warn err[0, 800] if ran.empty?
  status, out, err = Shop.sigfactory(dir, ENV["CHECK"] ? "check" : "rbs")
  abort "#{names.join(" ")}: #{out}#{err}"[0, 600] unless status == 0 || ENV["CHECK"]
  if ENV["CHECK"]
    forms.each_key do |name|
      path = "app/controllers/#{name}_controller.rb"
      line = File.readlines(File.join(dir, path)).index { _1.include?("@item.succ") }.to_i + 1
      said = out.lines.any? { _1.include?("#{path}:#{line}") }
      got, why = ran.fetch(name, ["nothing", ""])
      puts "#{said ? "ok   " : got.include?("nil") ? "WRONG" : "quiet"} #{name}: check #{said ? "reports" : "says nothing of"} line #{line} (got #{got}) #{why}"
    end
    puts out.lines.last(2) if ENV["CHECK"] == "out"
    next
  end
  rows = JSON.parse(File.read(File.join(dir, ".sigfactory/results.json"))).fetch("parameters")
  forms.each_key do |name|
    row = rows.find { _1["method"].to_s == "item_of_#{name}" || _1["name"].to_s == "item_of_#{name}" }
    row ||= rows.find { _1.values.include?("item_of_#{name}") } or next puts("none  #{name}: no such parameter")
    type, (got, why) = row["type"], ran.fetch(name, ["nothing", ""])
    lost = type && got.include?("nil") && !type.match?(/\bnil\b|\?/)
    puts "#{lost ? "WRONG" : type && !type.match?(/\bnil\b|\?/) ? "typed" : "ok   "} #{name}: #{type || "untyped"} (got #{got}) #{why unless why == '""'}"
  end
end
