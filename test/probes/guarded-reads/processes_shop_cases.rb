# frozen_string_literal: true

# A before_action keeps an action from a nil, and another process gives the
# controller other callbacks than the one that booted. Each controller hands
# @item to a method of its own, and the type of that parameter must hold what
# it gets. OPEN is not set while the app boots, and the file loads again with
# it, as a second process would.
guard = "before_action :set_item, :require_item\n"
made = lambda do |name, top, gate: "head :not_found unless @item", base: "ActionController::Base", first: ""|
  ["app/controllers/#{name}_controller.rb", "class #{name.capitalize}Controller < #{base}\n#{top.gsub(/^(?=.)/, "  ")}\n  def act_#{name}\n#{first}    item_of_#{name}(@item)\n    head :ok unless performed?\n  end\n\n  private\n\n  def set_item = @item = params[:id] == \"1\" ? 7 : nil\n  def require_item\n    #{gate}\n  end\n  def item_of_#{name}(item) = ($item = item)\nend\n"]
end

SHOP = {
  "insert" => [["config/application.rb", "require \"action_mailer/railtie\"", "require \"action_controller/railtie\"\n"]],
  "write" => [
    made.("settled", guard),
    made.("skipped", "#{guard}skip_before_action :require_item if ENV[\"OPEN\"]\n"),
    made.("branched", "#{guard}if ENV[\"OPEN\"]\n  skip_before_action :require_item\nend\n"),
    made.("excepted", "before_action :set_item\nbefore_action :require_item, except: (ENV[\"OPEN\"] ? :act_excepted : [])\n"),
    made.("listed", "before_action :set_item\nOPEN = ENV[\"OPEN\"] ? [:act_listed] : []\nbefore_action :require_item, except: OPEN\n"),
    made.("called", "def self.pass(**options)\n  skip_before_action :require_item, **options if ENV[\"OPEN\"]\nend\n#{guard}pass only: :act_called\n"),
    made.("rescued", guard, gate: "return if @item\n    begin\n      redirect_to \"https://elsewhere.example/\"\n    rescue StandardError\n      logger.info(\"no\")\n    end"),
    made.("plain", "PLAIN = %i[index]\nbefore_action :set_item\nbefore_action :require_item, except: PLAIN\n"),
    made.("grown", "GROWN = %i[index]\nGROWN << :act_grown if ENV[\"OPEN\"]\nbefore_action :set_item\nbefore_action :require_item, except: GROWN\n"),
    made.("filled", "def self.gate_but(list)\n  list << :act_filled if ENV[\"OPEN\"]\n  before_action :require_item, except: list\nend\nbefore_action :set_item\ngate_but %i[index]\n"),
    made.("gated", "before_action :set_item\ninclude(ENV[\"OPEN\"] ? OpenGate : ShutGate)\n"),
    made.("based", "", base: "(ENV[\"OPEN\"] ? OpenBase : ShutBase)"),
    made.("paged", guard, first: "    render_to_string(inline: \"<% controller.send(:wipe_paged) %>\")\n").then { |path, text| [path, text.sub("  def set_item", "  def wipe_paged = @item = nil\n  def set_item")] },
    ["app/controllers/concerns/open_gate.rb", "module OpenGate\n  extend ActiveSupport::Concern\nend\n"],
    ["app/controllers/concerns/shut_gate.rb", "module ShutGate\n  extend ActiveSupport::Concern\n  included { before_action :require_item }\nend\n"],
    ["app/controllers/open_base.rb", "class OpenBase < ActionController::Base\n  before_action :set_item\nend\n"],
    ["app/controllers/shut_base.rb", "class ShutBase < ActionController::Base\n  before_action :set_item, :require_item\nend\n"]
  ].to_h
}.freeze

ask = ->(name, id) { "$item = :unset; (#{name.capitalize}Controller.action(:act_#{name}).call(Rack::MockRequest.env_for(\"/?id=#{id}\")) rescue $error = $!); $item" }
again = ->(name) { "ENV[\"OPEN\"] = \"1\"; Object.send(:remove_const, :#{name.capitalize}Controller); load(Rails.root.join(\"app/controllers/#{name}_controller.rb\")); #{ask.(name, 2)}" }

CASES = [
  ["right: every process has the guard", ask.("settled", 1), "7", "SettledController#item_of_settled(item)"],
  ["skipped under a condition", again.("skipped"), "nil", "SkippedController#item_of_skipped(item)"],
  ["skipped in a branch", again.("branched"), "nil", "BranchedController#item_of_branched(item)"],
  ["a computed list of actions", again.("excepted"), "nil", "ExceptedController#item_of_excepted(item)"],
  ["a constant from the environment", again.("listed"), "nil", "ListedController#item_of_listed(item)"],
  ["a class method with a condition", again.("called"), "nil", "CalledController#item_of_called(item)"],
  ["a halt that an error keeps from answering", ask.("rescued", 2), "nil", "RescuedController#item_of_rescued(item)"],
  ["right: a list that nothing changes", ask.("plain", 1), "7", "PlainController#item_of_plain(item)"],
  ["a list that grows after its write", again.("grown"), "nil", "GrownController#item_of_grown(item)"],
  ["a list that the class method grows", again.("filled"), "nil", "FilledController#item_of_filled(item)"],
  ["a module that the environment chooses", again.("gated"), "nil", "GatedController#item_of_gated(item)"],
  ["a superclass that the environment chooses", again.("based"), "nil", "BasedController#item_of_based(item)"],
  ["a page that writes on its controller", ask.("paged", 1), "nil", "PagedController#item_of_paged(item)"]
].freeze
