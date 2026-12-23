# frozen_string_literal: true

# Writes into a copy of the shop a method for each place of a Rails method that is handed a value, and a
# call of it for each value. In that copy, with `bin/rails runner right_calls.rb`:
#   run         prints the calls that come back, one name a line
#   write FILE  writes the calls that FILE names, so each of them is right
# `sigfactory check` with SIGFACTORY_INTERFACES=1 may report none of what `write` wrote.
VALUES = {
  "nil" => "nil", "false" => "false", "true" => "true", "int" => "3", "ok" => "200", "float" => "1.5", "text" => "\"a\"", "empty" => "\"\"", "code" => "\"404\"", "symbol" => ":ok", "safe" => "\"a\".html_safe",
  "record" => "handed_order", "new_record" => "Order.new", "id" => "handed_order.id", "class" => "Order", "relation" => "Order.all", "model_name" => "Order.model_name", "list" => "[handed_order, 1]", "ids" => "[1, 2]",
  "hash" => "{ alt: \"a\" }", "string_hash" => "{ \"alt\" => \"a\" }", "empty_hash" => "{}", "indifferent" => "{ alt: \"a\" }.with_indifferent_access", "options" => "ActiveSupport::OrderedOptions.new",
  "date" => "Date.new(2026, 1, 2)", "time" => "Time.current", "decimal" => "BigDecimal(\"1.5\")", "duration" => "5.minutes", "money" => "Money.new(3)", "range" => "(1..2)",
  "path" => "Rails.root.join(\"Gemfile\")", "path_text" => "Rails.root.join(\"Gemfile\").to_s", "file" => "File.open(Rails.root.join(\"Gemfile\"))", "tempfile" => "Tempfile.new", "io" => "StringIO.new(\"a\")", "uri" => "URI(\"http://example.com/\")",
  "decorated" => "HandedDecorator.new(handed_order)", "delegating" => "HandedForwarder.new(handed_order)", "form" => "HandedForm.new", "keyed" => "HandedKeyed.new", "param" => "HandedParam.new",
  "struct" => "HandedPair.new(1, 2)", "params" => "ActionController::Parameters.new(alt: \"a\")", "permitted" => "ActionController::Parameters.new(alt: \"a\").permit(:alt)", "proc" => "-> { 1 }", "object" => "Object.new",
  "signed" => "handed_order.signed_id", "signed_text" => "HandedSupport::VERIFIER.generate(\"x\")", "signed_safe" => "HandedSupport::VERIFIER.generate(\"x\").html_safe", "json" => "JSON.parse(\"{}\")", "status" => "Rack::Utils::HTTP_STATUS_CODES.key(\"OK\")",
  "chars" => "\"abc\".mb_chars", "inquiry" => "\"abc\".inquiry", "env" => "Rails.env", "set" => "Set[1]", "association" => "handed_order.line_items", "error" => "handed_order.errors", "upload" => "Rack::Test::UploadedFile.new(Rails.root.join(\"Gemfile\").to_s)"
}.freeze
VIEW = {
  "sanitize" => "sanitize(v)", "sanitize_tags" => "sanitize(v, tags: %w[b])", "image" => "image_tag(\"a.png\", v)", "dom" => "dom_id(v)", "dom_edit" => "dom_id(v, :edit)", "field" => "file_field_tag(v)",
  "route" => "order_path(v)", "route_url" => "order_url(v)", "route_json" => "order_path(v, format: :json)", "anchor" => "order_path(1, anchor: v)", "anchor_url" => "card_url(1, anchor: v)"
}.freeze
CONTROLLER = { "status" => "render(plain: \"a\", status: v)", "status_json" => "render(json: {}, status: v)", "file" => "send_file(v)", "named" => "send_file(v, filename: \"a\")" }.freeze
OTHER = { "find_signed" => "Order.find_signed!(v)", "verify" => "HandedSupport::VERIFIER.verify(v)" }.freeze
SUPPORT = <<~RUBY
  module HandedSupport
    VERIFIER = ActiveSupport::MessageVerifier.new("s" * 32)
    def handed_order = Order.first!
  end
  class HandedDecorator < SimpleDelegator
    def label = "a"
  end
  class HandedForwarder
    def initialize(order) = @order = order
    delegate :to_model, :to_key, :to_param, :to_i, to: :@order
  end
  class HandedForm
    include ActiveModel::Model
    def persisted? = false
  end
  class HandedKeyed
    extend ActiveModel::Naming
    def to_key = [1]
  end
  class HandedParam
    def to_param = "a-b"
  end
  HandedPair = Struct.new(:one, :two)
RUBY
kept = ARGV[1] && File.readlines(ARGV[1], chomp: true)
write = lambda do |ways, open|
  calls = lambda do |way|
    VALUES.filter_map { |name, value| "  def #{way}__#{name} = #{way}_of(#{value})\n" if kept.nil? || kept.include?("#{way}__#{name}") }.join
  end
  "#{open}\n  include HandedSupport\n#{ways.map { |way, code| "  def #{way}_of(v) = #{code}\n#{calls.call(way)}" }.join}end\n"
end
FILES = {
  "app/models/handed_support.rb" => SUPPORT, "app/helpers/handed_helper.rb" => write.call(VIEW, "module HandedHelper"),
  "app/controllers/handed_controller.rb" => write.call(CONTROLLER, "class HandedController < ApplicationController"), "app/models/handed_others.rb" => write.call(OTHER, "class HandedOthers")
}.freeze
if ARGV.first == "write"
  FILES.each { |path, text| File.write(Rails.root.join(path), text) }
else
  eval(FILES.values.join("\n"), TOPLEVEL_BINDING)
  ActiveRecord::Base.connection.begin_transaction(joinable: false)
  ActiveRecord::Base.connection.disable_referential_integrity { Order.new(customer_id: 1).save(validate: false) }
  { VIEW => HandedHelper, CONTROLLER => HandedController, OTHER => HandedOthers }.each do |ways, holder|
    ways.keys.product(VALUES.keys) do |way, name|
      c = (holder == HandedController ? HandedController : ApplicationController).new
      c.set_request!(ActionDispatch::TestRequest.create)
      c.set_response!(ActionDispatch::Response.new)
      on = holder == HandedController ? c : (holder == HandedOthers ? HandedOthers.new : c.view_context.extend(HandedHelper))
      on.send("#{way}__#{name}")
      puts "#{way}__#{name}"
    rescue StandardError, NotImplementedError => e
      warn "#{way}__#{name} #{e.class} #{e.message[0, 60]}" if ENV["WHY"]
    end
  end
end
