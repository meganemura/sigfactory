# Writes one shop a form for a def that ends with `params.fetch(:key, {}).permit(...)`: ruby forms.rb DIR
# RUN in a file gives the value of the form in a booted shop, beside a control whose request holds an order.
require "fileutils"
@dir = ARGV.fetch(0)
FileUtils.mkdir_p(@dir)
def form(name, body = "params.fetch(:order, {}).permit(:note)", given: "{ order: { note: \"gift\", count: 1 } }", files: {}, more: "")
  odd = "class ParcelsController < ActionController::Base\n#{more}  private\n\n  def odd_params\n    #{body}\n  end\nend\n"
  control = "class CratesController < ActionController::Base\n  private def plain_params = params.fetch(:order, {}).permit(:note)\nend\n"
  shop = { "write" => { "app/controllers/parcels_controller.rb" => odd, "app/controllers/crates_controller.rb" => control }.merge(files) }
  run = "ParcelsController.new.tap { |one| one.request = ActionDispatch::TestRequest.create; one.params = ActionController::Parameters.new(#{given}) }.send(:odd_params)"
  File.write("#{@dir}/#{name}_shop_cases.rb", "SHOP = #{shop.inspect}.freeze\nRUN = #{run.inspect}\nCASES = #{[["#{name} odd", nil, "Object.new", "ParcelsController#odd_params"], ["#{name} control", nil, "Object.new", "CratesController#plain_params"]].inspect}.freeze\n")
end
put = "params[:order] = %s\n    params.fetch(:order, {}).permit(:note)"
rule = ->(text) { { "app/models/parcel_rule.rb" => text } }
starts = ->(text) { { "config/initializers/odd.rb" => "#{text}\n" } }
form("plain")
{ "string" => "\"x\"", "empty" => "\"\"", "list" => "[{ note: 1 }]", "none" => "nil", "number" => "1", "file" => "ActionDispatch::Http::UploadedFile.new(tempfile: Tempfile.new)", "hash_list" => "{ \"0\" => { note: 1 } }" }.each do |name, value|
  form("value_#{name}", given: "{ order: #{value} }")
end
form("missing", given: "{}")
form("no_default", "params.fetch(:order).permit(:note)")
form("default_filled", "params.fetch(:other, { note: 1 }).permit(:note)")
form("default_keywords", "params.fetch(:other, note: 1).permit(:note)")
{ "compact" => "", "slice" => "(:note)", "except" => "(:note)", "merge" => "(a: 1)", "reverse_merge" => "(a: 1)" }.each { |way, rest| form("then_#{way}", "params.fetch(:order, {}).permit(:note).#{way}#{rest}") }
form("then_merge_block", "params.fetch(:order, {}).permit(:note).merge(a: 1) { |*| 2 }")
form("then_slice_splat", "params.fetch(:order, {}).permit(:note).slice(*[])")
form("then_to_h", "params.fetch(:order, {}).permit(:note).to_h")
form("then_all", "params.fetch(:order, {}).permit(:note).merge(a: nil).compact.except(:note).slice(:a)")
# An object of the app that answers permit, put into the parameters.
form("put_def", format(put, "ParcelRule.new"), files: rule["class ParcelRule\n  def permit(*) = 1\nend\n"])
form("put_struct", format(put, "ParcelRule.new(->(*) { 1 })"), files: rule["ParcelRule = Struct.new(:way) do\n  alias_method :permit, :then\nend\n"])
form("put_member", format(put, "ParcelRule.new(1)"), files: rule["class ParcelRule < Struct.new(:permit)\n  def permit(*) = super()\nend\n"])
form("put_missing", format(put, "ParcelRule.new"), files: rule["class ParcelRule\n  def method_missing(*) = 1\n  def respond_to_missing?(*) = true\nend\n"])
form("put_delegator", format(put, "SimpleDelegator.new(ParcelRule)"), files: rule["class ParcelRule\n  define_singleton_method(:permit) { |*| 1 }\nend\n"])
form("put_alias", format(put, "ParcelRule.new"), files: rule["class ParcelRule\n  def allow(*) = 1\n  alias permit allow\nend\n"])
form("put_defined", format(put, "ParcelRule.new"), files: rule["class ParcelRule\n  %i[permit].each { |way| define_method(way) { |*| 1 } }\nend\n"])
form("put_text", format(put, "ParcelRule.new"), files: rule["class ParcelRule\n  class_eval \"def permit(*) = 1\"\nend\n"])
form("put_delegate", format(put, "ParcelRule.new"), files: rule["class ParcelRule\n  delegate :permit, to: :other\n  def other = Class.new { def self.permit(*) = 1 }\nend\n"])
form("put_forwardable", format(put, "ParcelRule.new"), files: rule["class ParcelRule\n  extend Forwardable\n  def_delegator :self, :allow, :permit\n  def allow(*) = 1\nend\n"])
form("put_open_struct", format(put, "ParcelRule.make"), files: rule["require \"ostruct\"\nclass ParcelRule\n  def self.make = OpenStruct.new(permit: 1).tap { |one| one.define_singleton_method(:permit) { |*| 1 } }\nend\n"])
form("put_scope", format(put, "Order.all"), files: starts["Rails.application.config.to_prepare { Order.scope(:permit, ->(*) { 1 }) }"])
form("put_scope_symbol", format(put, "Order"), files: starts["Rails.application.config.to_prepare { Order.class_eval { scope :permit, ->(*) { [1] } } }"])
form("put_mock", format(put, "ParcelRule.new"), files: rule["class ParcelRule\n  class << self\n    def build(name) = define_method(name) { |*| 1 }\n  end\n  build :permit\nend\n"])
form("put_ordered", format(put, "ActiveSupport::OrderedOptions.new.merge(permit: 1)"))
form("put_configurable", format(put, "ParcelRule.new"), files: rule["class ParcelRule\n  include ActiveModel::AttributeMethods\n  attribute_method_suffix \"mit\"\n  define_attribute_method :per\n  def attributes = { \"per\" => 1 }\n  private def attributemit(*) = 1\nend\n"])
# Rails' own classes changed.
params = "ActionController::Parameters"
{ "permit" => "def permit(*) = 1", "fetch" => "def fetch(*) = 1", "slice" => "def slice(*) = 1", "compact" => "def compact = 1" }.each do |way, text|
  use = %w[slice compact].include?(way) ? "params.fetch(:order, {}).permit(:note).#{way}#{"(:note)" if way == "slice"}" : "params.fetch(:order, {}).permit(:note)"
  form("open_#{way}", use, files: starts["class #{params}\n  #{text}\nend"])
  form("front_#{way}", use, files: starts["#{params}.prepend(Module.new { #{text} })"])
  form("later_#{way}", "#{params}.define_method(:#{way}) { |*| 1 }\n    #{use}")
  form("one_#{way}", "params.define_singleton_method(:#{way}) { |*| 1 }\n    #{use}") if way == "fetch"
end
form("new_replaced", "params.fetch(:order, {}).permit(:note)", files: starts["class #{params}\n  def self.new(*) = 1.then { |one| caller.any? { _1.include?(\"permit\") } ? one : super }\nend"])
form("array_permit", files: starts["class Array\n  def permit(*) = map { 1 }\nend"], given: "{ order: [1] }")
form("object_permit", files: starts["module Permits\n  def permit(*) = 1\nend\nObject.include(Permits)"], given: "{ order: \"x\" }")
form("converted", files: starts["class #{params}\n  private def convert_hashes_to_parameters(*) = Class.new { def permit(*) = 1 }.new\nend"])
# The def's own exits, and params of another kind.
form("early", "return 1 if params.key?(:order)\n    params.fetch(:order, {}).permit(:note)")
form("rescued", "params.fetch(:order).permit(:note) rescue 1", given: "{}")
form("ensured", "params.fetch(:order).permit(:note)\n  rescue KeyError, ActionController::ParameterMissing\n    1", given: "{}")
form("own_params", more: "  def params = ParcelRule.new\n", files: rule["class ParcelRule\n  def fetch(*) = Class.new { def self.permit(*) = 1 }\nend\n"])
form("local_params", "params = { order: ParcelRule }\n    params.fetch(:order, {}).permit(:note)", files: rule["class ParcelRule\n  def self.permit(*) = 1\nend\n"])
form("raise_unknown", "params.fetch(:order, {}).permit(:count).tap { |one| one }", given: "{ order: { count: 1 } }")
# The same with `require`, which main has, and the plain calls beside the shapes.
req = "params.require(:order).permit(:note)"
putr = "params[:order] = %s\n    #{req}"
params = "ActionController::Parameters"
form("require_plain", req)
form("require_missing", format(putr, "ParcelRule.new"), files: rule["class ParcelRule\n  def method_missing(*) = 1\n  def respond_to_missing?(*) = true\nend\n"])
form("require_scope", format(putr, "Order.all"), files: starts["Rails.application.config.to_prepare { Order.scope(:permit, ->(*) { 1 }) }"])
form("require_later_merge", "#{params}.define_method(:merge) { |*| 1 }\n    #{req}.merge(a: 1)")
form("call_later_slice", "#{params}.define_method(:slice) { |*| 1 }\n    params.slice(:note)")
form("call_later_compact", "#{params}.define_method(:compact) { |*| 1 }\n    params.permit(:note).compact")
form("call_plain_slice", "params.slice(:note)")
form("put_scope_model", format(put, "Order.all"), files: { "app/models/order_note.rb" => "class OrderNote < ApplicationRecord\n  self.table_name = \"orders\"\n  scope :permit, ->(*) { [1] }\nend\n" }.merge(starts["1"])) 
form("put_enum", format(put, "OrderNote"), files: { "app/models/order_note.rb" => "class OrderNote < ApplicationRecord\n  self.table_name = \"orders\"\n  scope :permit, ->(*) { [1] }\nend\n" })
form("put_mattr", format(put, "ParcelRule"), files: rule["class ParcelRule\n  mattr_accessor :permit\n  thread_mattr_reader :allow\nend\n"])
form("put_let", format(put, "ParcelRule.new"), files: rule["class ParcelRule\n  extend ActiveModel::Callbacks\n  define_model_callbacks :permit\n  def run_permit_callbacks(*) = 1\nend\n"])
