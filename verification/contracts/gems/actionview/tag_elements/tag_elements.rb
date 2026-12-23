# frozen_string_literal: true

# The contract of what the elements of Action View's tag builder ask of an
# attribute, as `tag.div(title: value)` hands it over: nothing that some
# object lacks. Whatever the value is, the builder asks its class, whether
# it is nil or blank, for its JSON under `data`, and for its to_s.
# README.md beside this file says what it stands on.
#
# Boundary: this file reads what the conformance saw. It writes no
# signature: the gem says of a parameter that a method of the app only
# hands to an element that it takes any value. It loads no gem;
# tag_elements_conformance.rb loads Action View.

require_relative "../../../contract"

module Contracts
  class TagElements < Contract
    about "An element of Action View's tag builder takes any object at an attribute, and calls to_s on it on some way."

    TAG = "ActionView::Helpers::TagHelper"
    BUILDER = "#{TAG}::TagBuilder"
    JOIN = "ActionView::Helpers::OutputSafetyHelper#safe_join"

    stands_on "actionview",
      "lib/action_view/helpers/tag_helper.rb" => [
        "ActionView::Helpers::TagHelper#tag: if name.nil?",
        "ActionView::Helpers::TagHelper#tag_builder: @tag_builder ||= TagBuilder.new(self)",
        "ActionView::Helpers::TagHelper#build_tag_values: tag_values << tag_value.to_s if tag_value.present?",
        'ActionView::Helpers::TagHelper::TagBuilder.define_element: "def #{method_name}(content = nil, escape: true, **options, &block)" <<',
        'ActionView::Helpers::TagHelper::TagBuilder.define_void_element: "def #{method_name}(escape: true, **options, &block)" <<',
        'ActionView::Helpers::TagHelper::TagBuilder.define_self_closing_element: "def #{method_name}(content = nil, escape: true, **options, &block)" <<',
        "ActionView::Helpers::TagHelper::TagBuilder#method_missing: TagHelper.ensure_valid_html5_tag_name(name)",
        "ActionView::Helpers::TagHelper::TagBuilder#tag_string: content_tag_string(name, content, options, escape)",
        'ActionView::Helpers::TagHelper::TagBuilder#self_closing_tag_string: def self_closing_tag_string(name, options, escape = true, tag_suffix = " />")',
        "ActionView::Helpers::TagHelper::TagBuilder#content_tag_string: tag_options = tag_options(options, escape) if options",
        "ActionView::Helpers::TagHelper::TagBuilder#tag_options: next if key.blank?",
        # Rails after 8.1 adds each attribute to one String.
        [
          ["ActionView::Helpers::TagHelper::TagBuilder#tag_option: value = value.gsub('\"', \"&quot;\") if value.include?('\"')", "ActionView::Helpers::TagHelper::TagBuilder#prefix_tag_option: value = value.to_json"],
          ["ActionView::Helpers::TagHelper::TagBuilder#append_tag_option: value = value.gsub('\"', \"&quot;\") if value.include?('\"')", "ActionView::Helpers::TagHelper::TagBuilder#append_prefix_tag_option: value = value.to_json"]
        ]
      ],
      "lib/action_view/helpers/output_safety_helper.rb" => [
        "ActionView::Helpers::OutputSafetyHelper#safe_join: array.flatten.map! { |i| ERB::Util.unwrapped_html_escape(i) }.join(sep).html_safe"
      ]
    at_run_time "@tag_builder", guarded: "tag_builder alone writes it, with a TagBuilder. The gem gives no element a row where a text of the app spells tag_builder or TagBuilder."
    at_run_time "ActionView::Helpers::ContentExfiltrationPreventionHelper.prepend_content_exfiltration_prevention", free: "It chooses between the tag and the tag with a markup added. The attributes are written either way."
    at_run_time "$,", free: "It is the default separator of safe_join, which the builder calls with one of its own."
    observed_by "tag_elements_conformance"
    assumes "ERB::Util.unwrapped_html_escape, which writes an attribute, calls to_s on the value and nothing else",
      "no gem gives the tag builder, or Object, a method of an element's name, or gives a view another safe_join",
      "to_json, which Active Support gives every object, comes back for a value under data"

    BY = ["#{TAG}#tag", "#{TAG}#tag_builder", "#{TAG}#build_tag_values",
          "#{BUILDER}.define_element", "#{BUILDER}.define_void_element", "#{BUILDER}.define_self_closing_element",
          *%w[method_missing tag_string self_closing_tag_string content_tag_string tag_options tag_option prefix_tag_option append_tag_option append_prefix_tag_option].map { "#{BUILDER}##{_1}" },
          JOIN].freeze
    place "#{BUILDER}#*", place: "**", any: true, asks: %w[to_s], calls: %w[safe_join], by: BY
    # The one keyword of an element that is no attribute is only tested.
    place "#{BUILDER}#*", place: "escape", any: true, by: BY

    # The elements the conformance calls, one of each kind, and where it
    # puts the value.
    ELEMENTS = { "element" => :div, "void" => :br, "closing" => :circle, "custom" => :price_list }.freeze
    PLACES = %w[title class listed_class hash_class data under_data aria under_aria unescaped escape].freeze
    # An object with Object's own methods alone, and one with not even those.
    VALUES = { "plain" => true, "empty" => true, "bare" => false }.freeze
    # The places that take a value with none of an object's methods: only
    # the truth of the value is asked there.
    TESTED = %w[hash_class escape].freeze
    # The places where the builder calls to_s on the value itself. Under
    # data it calls to_json.
    WRITTEN = %w[title class listed_class data aria under_aria unescaped].freeze
    SEEN = ELEMENTS.keys.product(PLACES, VALUES.to_a).to_h do |element, place, (value, back)|
      ["#{element} #{place} #{value}", { "back" => back || TESTED.include?(place), "to_s" => value == "plain" && WRITTEN.include?(place) }]
    end.freeze

    def self.write(page)
      page.observed(**SEEN)
    end

    # TagElements.lean holds what the conformance saw to the model: a call
    # came back exactly where the value answers what the way to its place
    # asks, and to_s ran exactly where that way calls it.
    def self.certify(lean, report, _signatures)
      seen = report.fetch("observations")
      rows = ELEMENTS.keys.product(PLACES, VALUES.keys).map do |element, place, value|
        row = seen.fetch("#{element} #{place} #{value}")
        "(#{lean.tag(place)}, #{lean.tag(value)}, #{row.fetch("back") == true}, #{row.fetch("to_s") == true})"
      end
      lean.decide "agrees", lean.list(rows),
        about: "Each element of the tag builder took an object that answers only what every object answers, at each kind of attribute."
    end
  end
end
