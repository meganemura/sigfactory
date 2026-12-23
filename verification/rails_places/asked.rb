# frozen_string_literal: true

# What a method of Rails asks of the value that it is handed at a place.
# Each row says what every call that comes back has asked. This file calls the
# method with many values and many other arguments, and prints each value that
# the row leaves out although the call came back.
# Run it in a booted app: bin/rails runner asked.rb

require "action_text"
Rails.application.eager_load!

# Answers all that `value` answers but the names of `without`.
class But < BasicObject
  def initialize(value, *without) = (@value, @without = value, without)
  def respond_to?(name, all = false) = !@without.include?(name.to_sym) && @value.respond_to?(name, all)
  def is_a?(type) = ::Object.instance_method(:is_a?).bind_call(self, type)
  def class = ::But
  def nil? = false
  def ! = false
  def inspect = "#{@value.class} but #{@without.join(" ")}"
  def hash = @value.hash
  def instance_variable_get(*) = nil
  def method_missing(name, ...)
    return ::Kernel.raise(::NoMethodError, "no #{name}") if @without.include?(name)

    @value.public_send(name, ...)
  end
  def respond_to_missing?(...) = true
end
Texty = Class.new { def to_str = "http://example.com/a"; def inspect = "only to_str" }
Pathy = Class.new { def to_path = Rails.root.join("Gemfile").to_s; def inspect = "only to_path" }
Plain = Class.new { def inspect = "a plain object" }
Resolved = Class.new { def inspect = "an object of `resolve`" }
Keyed = Class.new { extend ActiveModel::Naming; def to_key = [1]; def inspect = "only to_key" }
class Modelled; include ActiveModel::API; def persisted? = false; def inspect = "a form object"; end
Handed = Class.new { def to_model = Order.first; def inspect = "only to_model" }
Empty = Class.new { def empty? = true; def html_safe = 1; def inspect = "only empty? and html_safe" }

file = Rails.root.join("Gemfile")
ActiveRecord::Base.connection.begin_transaction(joinable: false) # taken back when the process ends
ActiveRecord::Base.connection.disable_referential_integrity { Order.new(customer_id: 1).save(validate: false) }
saved = Order.first
# An app without Action Text: its Content needs one helper of its engine.
unless ActionText.const_defined?(:Engine)
  text = Gem.loaded_specs["actionpack"].full_gem_path.sub("actionpack", "actiontext")
  require "#{text}/app/helpers/action_text/content_helper"
end
VALUES = [nil, false, true, 0, 1, 404, 1.5, "", "a", "a/b", "/x", "?a", "http://example.com/", "404", "200 OK", "\xff", "a".html_safe, "".html_safe, :a, :back, :ok, :root, :"http://example.com/", [], ["a"], [:root], [[:root]], [nil], {}, { a: 1 }, { "status" => 1 }, { controller: "cards", action: "index" }, { status: 302, controller: "cards", action: "index" },
  ActionController::Parameters.new, ActionController::Parameters.new(controller: "cards", action: "index").permit!, ActiveSupport::HashWithIndifferentAccess.new, ActiveSupport::OrderedOptions.new, ActiveSupport::InheritableOptions.new, Set.new, Set["a"], 1..2, Object.new, Plain.new, Plain, String, Order, Module.new, Kernel, saved, Order.new, Order.all, Order.where(id: -1), Order.model_name, Time.now, Time.current, Date.today, 1.second, -> { "/x" }, -> { nil }, proc { :root }, "a".method(:upcase),
  file, file.to_s, File.open(file), Dir.new("."), StringIO.new("a"), $stdout, URI("http://example.com/"), Texty.new, Pathy.new, Resolved.new, Keyed.new, Modelled.new, Handed.new, Empty.new, SimpleDelegator.new("a"), SimpleDelegator.new(saved), Struct.new(:a).new(1), Data.define(:a).new(a: 1), "a".each_char, Nokogiri::HTML4.fragment("<b>a</b>"), Rational(200), BigDecimal("200"), Complex(200, 0), 200.0, Mime[:html], Rails.application, /a/, Enumerator::Lazy.new([1]) { }, Thread.current, Rails.root, $stdin, BasicObject.new].freeze

def answers(*names) = ->(v) { names.all? { |n| v.respond_to?(n, false) } }
def either(*tests) = ->(v) { tests.any? { |t| t.respond_to?(:call) && !t.is_a?(Module) ? t.call(v) : t === v } }
NONE = [NilClass, FalseClass].freeze
URL = [String, Symbol, Hash, Array, ActionController::Parameters, Class, answers(:to_model)].freeze

Rails.application.routes.draw { root to: "cards#index"; resources :orders; resources :cards; resolve("Resolved") { "/resolved" } }
class Asking < ActionController::Base
  attr_reader :shown
end
def controller = Asking.new.tap { |c| c.set_request!(ActionDispatch::TestRequest.create); c.set_response!(ActionDispatch::Response.new) }
def view = controller.view_context
Order.generates_token_for(:gift)
VERIFIER = ActiveSupport::MessageVerifier.new("s" * 32)
TURNED = ActiveSupport::MessageVerifier.new("s" * 32).rotate("t" * 32)
SIGNED = VERIFIER.generate("x")

ROWS = {
  "sanitize[0]" => [either(answers(:empty?), *NONE), ["<b>a</b>"], %i[empty?], [->(v) { view.sanitize(v) }, ->(v) { view.sanitize(v, tags: %w[a]) }, ->(v) { view.sanitize(v, scrubber: Rails::HTML::PermitScrubber.new) }]],
  "render status:" => [either(Symbol, answers(:to_i), *NONE), [200], %i[to_i], [->(v) { controller.render(plain: "a", status: v) }, ->(v) { controller.render(json: {}, status: v) }, ->(v) { controller.render(html: "a".html_safe, status: v) }, ->(v) { controller.render(body: nil, status: v) }, ->(v) { controller.render(inline: "a", status: v) }, ->(v) { controller.render_to_string(plain: "a", status: v) }]],
  "secure_compare[1]" => [answers(:bytesize), %w[a], %i[bytesize], [->(v) { ActiveSupport::SecurityUtils.secure_compare("a", v) }, ->(v) { ActiveSupport::SecurityUtils.secure_compare("abc", v) }, ->(v) { ActiveSupport::SecurityUtils.secure_compare("", v) }]],
  "verify[0]" => [answers(:valid_encoding?, :length, :[]), [SIGNED], %i[valid_encoding? length []], [->(v) { VERIFIER.verify(v) }, ->(v) { TURNED.verify(v) }, ->(v) { TURNED.verify(v, purpose: :a) }]],
  "find_signed![0]" => [answers(:valid_encoding?, :length, :[]), [saved.signed_id], %i[valid_encoding? length []], [->(v) { Order.find_signed!(v) }, ->(v) { Order.all.find_signed!(v) }]],
  "find_by_token_for[1]" => [either(answers(:valid_encoding?), NilClass), [saved.generate_token_for(:gift)], %i[valid_encoding? length []], [->(v) { Order.find_by_token_for(:gift, v) }, ->(v) { Order.all.find_by_token_for(:gift, v) }]],
  "image_tag[1]" => [answers(:symbolize_keys), [{ alt: "a" }], %i[symbolize_keys], [->(v) { view.image_tag("a.png", v) }, ->(v) { view.image_tag("http://example.com/a.png", v) }, ->(v) { view.image_tag("", v) }]],
  "send_file[0]" => [either(String, answers(:to_path), answers(:to_str)), [file, file.to_s], [], [->(v) { controller.send_file(v) }, ->(v) { controller.send_file(v, filename: "a") }, ->(v) { controller.send_file(v, url_based_filename: true) }]],
  "redirect_to[0]" => [either(*URL, Proc), [saved], %i[to_model], [->(v) { controller.redirect_to(v) }, ->(v) { controller.redirect_to(v, allow_other_host: true) }, ->(v) { controller.redirect_to(v, status: 303, notice: "a") }]],
  "link_to[0] with a block" => [either(*URL, *NONE), [saved], %i[to_model], [->(v) { view.link_to(v) { "a" } }, ->(v) { view.link_to(v, class: "a") { "a" } }, ->(v) { view.link_to(v, href: "/a") { "a" } }, ->(v) { view.link_to(v, "href" => "/a") { "a" } }]],
  "button_to[0] with a block" => [either(*URL, *NONE), [saved], %i[to_model], [->(v) { view.button_to(v) { "a" } }, ->(v) { view.button_to(v, method: :delete) { "a" } }, ->(v) { view.button_to(v, method: :get, params: { a: 1 }) { "a" } }]],
  "dom_id[0]" => [either(Class, answers(:to_model), answers(:to_key)), [saved], %i[to_model to_key], [->(v) { view.dom_id(v) }, ->(v) { view.dom_id(v, :edit) }, ->(v) { ActionView::RecordIdentifier.dom_id(v, "a") }]]
}.freeze
ANY = {
  "a route's place" => [->(v) { view.order_path(v) }, ->(v) { view.order_url(v) }, ->(v) { view.order_path(v, format: :json) }, ->(v) { view.edit_order_path(v) }, ->(v) { Rails.application.routes.url_helpers.order_path(v) }],
  "a route's anchor:" => [->(v) { view.order_path(1, anchor: v) }, ->(v) { view.orders_path(anchor: v) }],
  "file_field_tag[0]" => [->(v) { view.file_field_tag(v) }, ->(v) { view.file_field_tag(v, multiple: true) }],
  "Parameters#[]" => [->(v) { ActionController::Parameters.new(a: { b: 1 })[v] }, ->(v) { ActionController::Parameters.new[v] }], "Parameters#key?" => [->(v) { ActionController::Parameters.new(a: 1).key?(v) }],
  "Content.new[0]" => [->(v) { ActionText::Content.new(v).fragment.source.to_s }, ->(v) { ActionText::Content.new(v, canonicalize: false).fragment.source.to_s }]
}.freeze

def named(value) = (BasicObject === value && !(Object === value) ? (But === value ? value.inspect : "a BasicObject") : value.inspect[0, 60])
ROWS.each do |name, (allowed, right, asks, ways)|
  butted = right.flat_map { |r| asks.map { |a| But.new(r, a) } } + right.map { |r| But.new(r, *asks) }
  back = 0
  left = ways.each_with_index.flat_map do |way, at|
    (VALUES + butted + right).filter_map do |value|
      way.call(value)
      back += 1
      fits = begin allowed.call(value) rescue false end
      "#{named(value)} (way #{at + 1})" unless fits
    rescue StandardError, NotImplementedError, SystemStackError
      nil
    end
  end
  puts "#{left.empty? ? "holds" : "LEAVES OUT"}  #{name}: #{back} came back#{": " if left.any?}#{left.first(12).join("; ")}"
end
ANY.each do |name, ways|
  raised = ways.each_with_index.flat_map { |way, at| VALUES.filter_map { |v| (way.call(v); nil) rescue "#{named(v)} (way #{at + 1}: #{$!.class}: #{$!.message.lines.first.to_s.strip[0, 50]})" } }
  puts "any  #{name}: #{raised.size} raised: #{raised.first(14).join("; ")}"
end
