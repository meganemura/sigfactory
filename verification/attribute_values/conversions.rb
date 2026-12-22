# frozen_string_literal: true

# What an integer, a float, a decimal, and a string attribute hold after a
# write of an object that is none of these. The cast calls `to_i`, `to_f`,
# `to_d`, or `to_s` on it, so the answer is the object's own. Run it in a
# Rails app:
#
#   bin/rails runner conversions.rb

require "ostruct"
require "json"
Rails.application.eager_load!

class Form
  include ActiveModel::Attributes

  attribute :integer, :integer
  attribute :float, :float
  attribute :decimal, :decimal
  attribute :string, :string
end

NAMES = { "to_i" => "x", "to_f" => "x", "to_d" => "x", "to_s" => 3 }.freeze
silent = ActiveSupport::Deprecation.new.tap { _1.silenced = true }

RUBY = {
  "a plain object" => -> { Object.new }, "a Range" => -> { 1..2 }, "an Array" => -> { [1] }, "a Hash" => -> { { a: 1 } },
  "a Rational" => -> { 1r }, "a Complex" => -> { Complex(1, 2) }, "a Date" => -> { Date.today }, "a class" => -> { String },
  "a Struct" => -> { Struct.new(:a).new(1) }, "a SimpleDelegator of a text" => -> { SimpleDelegator.new("7") }
}.freeze

# Classes of a library that define a conversion, or answer a name they do not define.
LIBRARIES = {
  "a Duration" => -> { 1.day }, "a TimeWithZone" => -> { Time.zone.now }, "a StringInquirer" => -> { "a".inquiry }, "Chars" => -> { "12".mb_chars },
  "OrderedOptions" => -> { ActiveSupport::OrderedOptions.new.merge!(a: 1) }, "configuration.x" => -> { Rails.configuration.x },
  "configuration.x.unset" => -> { Rails.configuration.x.unset }, "credentials" => -> { Rails.application.credentials }, "config" => -> { Rails.application.config },
  "a view's tag" => -> { ActionView::Base.empty.tag }, "Parameters" => -> { ActionController::Parameters.new(a: 1) },
  "an OptionMerger" => -> { ActiveSupport::OptionMerger.new(Object.new, {}) }, "a DeprecatedObjectProxy" => -> { ActiveSupport::Deprecation::DeprecatedObjectProxy.new("7", "m", silent) },
  "a Mime::Type" => -> { Mime[:html] }, "a Mail::Message" => -> { Mail.new }, "OpenStruct" => -> { OpenStruct.new(a: 1) },
  "a Nokogiri node" => -> { Nokogiri::XML("<a>1</a>").root }, "a Nokogiri builder" => -> { Nokogiri::XML::Builder.new }
}.freeze

APP = {
  "a def of each name" => -> { Class.new { NAMES.each { |name, value| define_method(name) { value } } }.new },
  "method_missing that gives self" => -> { Class.new { def method_missing(*) = self }.new },
  "a member of a Data with the name" => -> { Data.define(:to_i).new("x") }
}.freeze

DATA = {
  "OpenStruct with the keys from a JSON text" => -> { JSON.parse(JSON.generate(NAMES), object_class: OpenStruct) },
  "OrderedOptions with the keys from a JSON text" => -> { ActiveSupport::OrderedOptions.new.merge!(JSON.parse(JSON.generate(NAMES)).symbolize_keys) }
}.freeze

classes = { "integer" => Integer, "float" => Float, "decimal" => BigDecimal, "string" => String }
{ "Ruby" => RUBY, "libraries" => LIBRARIES, "the app's own code" => APP, "a key of outside data" => DATA }.each do |title, objects|
  puts "== #{title}"
  objects.each do |name, make|
    cells = classes.map do |attribute, type|
      form = Form.new
      form.public_send("#{attribute}=", make.call)
      value = form.public_send(attribute)
      NilClass === value ? "nil" : type === value ? "holds" : "WRONG"
    rescue StandardError
      "raises"
    end
    puts format("%-46s %s", name, classes.keys.zip(cells).map { |pair| pair.join(" ").ljust(15) }.join)
  end
end
