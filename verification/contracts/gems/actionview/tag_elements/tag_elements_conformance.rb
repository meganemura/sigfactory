# frozen_string_literal: true

# Hands an object at each kind of attribute to one element of each kind
# that the tag builder makes, and says whether the call came back and
# whether it called to_s on the object. The object answers what every
# object answers and nothing else, so an element that asked for more would
# not come back.

require_relative "../../../conformance"
require_relative "tag_elements"

Contracts::Conformance.run("tag_elements", plan: :required) do |check|
  # As a booted application has them: the builder names BigDecimal and
  # to_json without a require of its own.
  require "active_support/all"
  require "action_view"

  plain = Class.new do
    attr_reader :written

    def to_s
      @written = true
      "<paid>"
    end
  end
  at = {
    "title" => ->(value) { { title: value } },
    "class" => ->(value) { { class: value } },
    "listed_class" => ->(value) { { class: ["row", [value]] } },
    "hash_class" => ->(value) { { class: { "row" => value } } },
    "data" => ->(value) { { data: value } },
    "under_data" => ->(value) { { data: { order: value } } },
    "aria" => ->(value) { { aria: value } },
    "under_aria" => ->(value) { { aria: { label: value } } },
    "unescaped" => ->(value) { { title: value, escape: false } },
    "escape" => ->(value) { { title: "Paid", escape: value } }
  }
  view = ActionView::Base.with_empty_template_cache.new(ActionView::LookupContext.new([]), {}, nil)
  seen = check.observing do
    Contracts::TagElements::SEEN.keys.to_h do |row|
      element, place, kind = row.split
      value = { "plain" => plain.new, "empty" => nil }.fetch(kind) { BasicObject.new }
      options = at.fetch(place).(value)
      back = begin
        view.tag.public_send(Contracts::TagElements::ELEMENTS.fetch(element), **options).instance_of?(ActiveSupport::SafeBuffer)
      rescue NoMethodError
        false
      end
      [row, { "back" => back, "to_s" => kind == "plain" && value.written == true }]
    end
  end
  check.holds("an element is a method of the builder, or one that method_missing answers") do
    [:div, :br, :circle, :price_list].map { ActionView::Helpers::TagHelper::TagBuilder.public_method_defined?(_1) } == [true, true, true, false]
  end
  check.holds("the builder's own public methods are the ones the gem leaves out") do
    builder = ActionView::Helpers::TagHelper::TagBuilder
    own = builder.public_instance_methods(false).map(&:to_s) - builder.public_instance_methods(false).select { builder.instance_method(_1).parameters.include?([:keyrest, :options]) }.map(&:to_s)
    # Rails 8.0 and older have four more, which are private later.
    [%w[attributes content_tag_string tag_options], %w[attributes boolean_tag_option content_tag_string self_closing_tag_string tag_option tag_options tag_string]].include?(own.sort)
  end
  check.saw(**seen)
end
