# frozen_string_literal: true

# A find that counts on a variable of its controller (`found = Customer.find(key) if @sure`), while the record's own callback reaches
# the controller in another way than by `self` and clears the variable. Rails runs after_find for each record of the list, so the list
# goes on. "right" and "right in a concern" must be typed; every other one is wrong where it has a type without Array.
WAYS = {
  "right" => ["1", ""],
  "tap" => ["tap { |one| Kept.owner = one }", "Kept.owner&.wipe_tap"],
  "itself" => ["Kept.owner = itself", "Kept.owner&.wipe_itself"],
  "view_context" => ["Kept.owner = view_context", "Kept.owner&.controller&.wipe_view_context"],
  "helpers" => ["Kept.owner = helpers", "Kept.owner&.controller&.wipe_helpers"],
  "request" => ["Kept.owner = request", "Kept.owner&.controller_instance&.wipe_request"],
  "kept_method" => ["Kept.owner = method(:wipe_kept_method)", "Kept.owner&.call"],
  "kept_block" => ["Kept.owner = -> { wipe_kept_block }", "Kept.owner&.call"],
  "kept_writer" => ["Kept.owner = -> { @sure_kept_writer = nil }", "Kept.owner&.call"],
  "kept_proc" => ["Kept.owner = :wipe_kept_proc.to_proc.curry(1)", ""],
  "enumerator" => ["Kept.owner = to_enum(:wipe_enumerator)", "Kept.owner&.next"],
  "binding" => ["Kept.owner = binding.receiver", "Kept.owner&.wipe_binding"],
  "subscribed" => ["ActiveSupport::Notifications.subscribe(\"sql.active_record\") { wipe_subscribed }", ""]
}.freeze
camel = ->(name) { name.split("_").map(&:capitalize).join }
body = lambda { |name, line|
  "  def show = head(:ok)\n  def wipe_#{name} = @sure_#{name} = nil\n\n  private\n\n  def set\n    @sure_#{name} = Customer.first\n    #{line}\n  end\n\n" \
    "  def picked(key)\n    found = nil\n    found ||= Customer.find(key) if @sure_#{name}\n    found.name if @sure_#{name}\n    found\n  end\n"
}
only = ENV["ONLY"]&.split(",")
ways = only ? WAYS.slice("right", *only) : WAYS
files = ways.to_h { |name, (line, _)| ["app/controllers/way_#{name}_controller.rb", "class Way#{camel.(name)}Controller < ActionController::Base\n#{body.(name, line)}end\n"] }
files["app/controllers/concerns/way_shared.rb"] = "module WayShared\n#{body.("shared", "1")}end\n"
files["app/controllers/way_holder_controller.rb"] = "class WayHolderController < ActionController::Base\n  include WayShared\nend\n"
files["app/models/kept.rb"] = "class Kept < ActiveSupport::CurrentAttributes\n  attribute :owner, :which\nend\n"
files["app/models/concerns/way_told.rb"] = "module WayTold\n  extend ActiveSupport::Concern\n  included { after_find :tell_way }\n  def tell_way\n#{ways.reject { |_, (_, line)| line.empty? }.map { |name, (_, line)| "    #{line} if Kept.which == \"way of #{name.tr("_", " ")}\"\n" }.join}  end\nend\n"
SHOP = {
  "config" => "\nSigfactory.infer_types = true\n",
  "write" => files,
  "insert" => [["app/models/customer.rb", "  include Labelled", "  include WayTold\n"],
               ["config/application.rb", "require \"action_mailer/railtie\"", "require \"action_controller/railtie\"\n"]]
}.freeze
ADA = "Instance[%w[Customer ApplicationRecord ActiveRecord::Base Object]]"
CASES = [*ways.keys.map { |name| [name, nil, name == "right" ? ADA : "[1]", "Way#{camel.(name)}Controller#picked"] }, ["right in a concern", nil, ADA, "WayShared#picked"]].freeze
