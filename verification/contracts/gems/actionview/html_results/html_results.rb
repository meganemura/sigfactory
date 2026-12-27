# frozen_string_literal: true

# The contract of what Action View's helpers that build HTML give:
# link_to, button_to, image_tag, tag with a name, content_tag, form_with,
# raw, and safe_join, with String#html_safe, which each of them ends
# with, and the methods of ActiveSupport::SafeBuffer that give a buffer
# again. Each body ends with html_safe on a String, with another helper of
# the list on self, or with a buffer that something was added to, and
# gives nothing else: no branch gives nil. So a call that returns gives an
# ActiveSupport::SafeBuffer. tag with no name gives the builder of
# elements, whose method for each element gives a buffer too; tag with a
# value that may be nil may give either, so it
# reaches an overload that gives untyped, as raw and safe_join do for a value
# whose to_s, flatten, or join the app may define. README.md beside this
# file says what it stands on.
#
# Boundary: this file writes no signature of its own: the gem ships the
# types. It loads no gem; html_results_conformance.rb loads Action View.

require_relative "../../../contract"

module Contracts
  class HtmlResults < Contract
    about "Action View's link_to, button_to, image_tag, content_tag, form_with, tag with a name, raw of a String, and safe_join of an Array give an ActiveSupport::SafeBuffer, as String#html_safe does."

    BUFFER = "::ActiveSupport::SafeBuffer"
    HELPERS = "ActionView::Helpers"
    TAG = "#{HELPERS}::TagHelper"
    BUILDER = "#{TAG}::TagBuilder"

    stands_on "activesupport", "lib/active_support/core_ext/string/output_safety.rb" => [
      "String#html_safe: ActiveSupport::SafeBuffer.new(self)",
      "ActiveSupport::SafeBuffer#+: dup.concat(other)",
      "ActiveSupport::SafeBuffer#concat: self",
      "ActiveSupport::SafeBuffer#safe_concat: original_concat(value)",
      "ActiveSupport::SafeBuffer#html_safe?: @html_unsafe.nil?",
      "ActiveSupport::SafeBuffer#to_s: self"
    ]
    stands_on "actionview",
      "lib/action_view/helpers/tag_helper.rb" => [
        "ActionView::Helpers::TagHelper#tag: if name.nil?",
        "ActionView::Helpers::TagHelper#content_tag: tag_builder.content_tag_string(name, capture(&block), options, escape)",
        "ActionView::Helpers::TagHelper#content_tag: tag_builder.content_tag_string(name, content_or_options_with_block, options, escape)",
        "ActionView::Helpers::TagHelper#tag_builder: @tag_builder ||= TagBuilder.new(self)",
        'ActionView::Helpers::TagHelper::TagBuilder#content_tag_string: "<#{name}#{tag_options}>#{PRE_CONTENT_STRINGS[name]}#{content}</#{name}>".html_safe',
        "ActionView::Helpers::TagHelper::TagBuilder#tag_string: content_tag_string(name, content, options, escape)",
        "ActionView::Helpers::TagHelper::TagBuilder#method_missing: TagHelper.ensure_valid_html5_tag_name(name)",
        'ActionView::Helpers::TagHelper::TagBuilder#self_closing_tag_string: "<#{name}#{tag_options(options, escape)}#{tag_suffix}".html_safe'
      ],
      "lib/action_view/helpers/url_helper.rb" => [
        'ActionView::Helpers::UrlHelper#link_to: content_tag("a", name || url, html_options, &block)',
        'ActionView::Helpers::UrlHelper#button_to: html = content_tag("form", inner_tags, form_options)',
        "ActionView::Helpers::UrlHelper#button_to: prevent_content_exfiltration(html)"
      ],
      "lib/action_view/helpers/asset_tag_helper.rb" => ['ActionView::Helpers::AssetTagHelper#image_tag: tag("img", options)'],
      "lib/action_view/helpers/output_safety_helper.rb" => [
        "ActionView::Helpers::OutputSafetyHelper#raw: stringish.to_s.html_safe",
        "ActionView::Helpers::OutputSafetyHelper#safe_join: array.flatten.map! { |i| ERB::Util.unwrapped_html_escape(i) }.join(sep).html_safe"
      ],
      "lib/action_view/helpers/content_exfiltration_prevention_helper.rb" => [
        "ActionView::Helpers::ContentExfiltrationPreventionHelper#prevent_content_exfiltration: CONTENT_EXFILTRATION_PREVENTION_MARKUP + html",
        "ActionView::Helpers::ContentExfiltrationPreventionHelper#prevent_content_exfiltration: html"
      ],
      "lib/action_view/helpers/form_tag_helper.rb" => [
        "ActionView::Helpers::FormTagHelper#form_tag_html: html = tag(:form, html_options, true) + extra_tags",
        "ActionView::Helpers::FormTagHelper#button_tag: content_tag :button, options, &block",
        "ActionView::Helpers::FormTagHelper#button_tag: content_tag :button, content_or_options || \"Button\", options",
        "ActionView::Helpers::FormTagHelper#form_tag_html: prevent_content_exfiltration(html)",
        "ActionView::Helpers::FormTagHelper#form_tag_with_body: html = content_tag(:form, safe_join([extra_tags, content]), html_options)",
        "ActionView::Helpers::FormTagHelper#form_tag_with_body: prevent_content_exfiltration(html)"
      ],
      "lib/action_view/helpers/form_helper.rb" => [
        "ActionView::Helpers::FormHelper#form_with: form_tag_with_body(html_options, output)",
        "ActionView::Helpers::FormHelper#form_with: form_tag_html(html_options)"
      ]
    # Rails 8.2 defines link_to and button_to in a module of their own.
    stands_on "actionview",
      "lib/action_view/helpers/navigation_helper.rb" => [
        'ActionView::Helpers::NavigationHelper#link_to: content_tag("a", name || url, html_options, &block)',
        "ActionView::Helpers::NavigationHelper#button_to: form_tag(url || false, form_options) { inner_tags }"
      ],
      "lib/action_view/helpers/form_tag_helper.rb" => ["ActionView::Helpers::FormTagHelper#form_tag: form_tag_with_body(html_options, capture(&block))"],
      part: :navigation
    at_run_time "@tag_builder", guarded: "tag_builder alone writes it, with a TagBuilder. A write of the app's, by name or by a name its text does not give, takes the types that read it away."
    at_run_time "ActionView::Helpers::ContentExfiltrationPreventionHelper.prepend_content_exfiltration_prevention", free: "It chooses between the buffer and the markup with the buffer added, which are both a buffer."
    at_run_time "ActionView::Helpers::ContentExfiltrationPreventionHelper::CONTENT_EXFILTRATION_PREVENTION_MARKUP", free: "The file that defines the method makes it from four buffers added together, and a constant that is set again says so."
    at_run_time "ActiveSupport::SafeBuffer#@html_unsafe", free: "It decides what is escaped and what html_safe? says. The value is a buffer either way."
    at_run_time "$,", free: "It is the default separator of safe_join, which puts it between the parts of the text."
    at_run_time "ActionView::Helpers::FormHelper.form_with_generates_ids", free: "It chooses the ids of the fields. The form is a buffer either way."
    observed_by "html_results_conformance"
    assumes "no gem gives a view another body of one of these helpers after the app booted; what the booted app holds ahead of them, the gem reads, and it asks the checked code on each run for a body that the code gives by name"
    assumes "a subclass of String gives a String from to_s, and a subclass of Array an Array from flatten and a String from join"

    SAFE = "String#html_safe"
    PLUS = ["ActiveSupport::SafeBuffer#+", "ActiveSupport::SafeBuffer#concat"].freeze
    CONTENT = ["#{TAG}#content_tag", "#{TAG}#tag_builder", "#{BUILDER}#content_tag_string", SAFE].freeze
    ELEMENTS = ["#{BUILDER}#tag_string", "#{BUILDER}#self_closing_tag_string", "#{BUILDER}#content_tag_string"].freeze
    PREVENTED = ["#{HELPERS}::ContentExfiltrationPreventionHelper#prevent_content_exfiltration", *PLUS].freeze
    MADE = ["ActiveSupport::SafeBuffer"].freeze
    MADE_OF = [*MADE, BUILDER].freeze
    BLOCK = "?{ (untyped) -> untyped }"
    # These helpers capture without passing a builder to the block.
    CAPTURE = "?{ () -> untyped }"
    # What a String's own to_s, flatten, and join settle: a value of a class
    # that the app may give a to_s of its own reaches the second overload.
    TEXT = "::String | ::Symbol | ::Integer | ::Float | bool | nil"

    TYPES = {
      SAFE => "() -> #{BUFFER}",
      "ActiveSupport::SafeBuffer#+" => "(untyped other) -> #{BUFFER}",
      "ActiveSupport::SafeBuffer#concat" => "(untyped value) -> #{BUFFER}",
      "ActiveSupport::SafeBuffer#safe_concat" => "(untyped value) -> #{BUFFER}",
      "ActiveSupport::SafeBuffer#html_safe?" => "() -> bool",
      "ActiveSupport::SafeBuffer#to_s" => "() -> #{BUFFER}",
      "#{TAG}#tag" => "() -> ::#{BUILDER} | (::String | ::Symbol name, ?untyped options, ?untyped open, ?untyped escape) -> #{BUFFER} | (?untyped name, ?untyped options, ?untyped open, ?untyped escape) -> untyped",
      # The elements of the builder: one that takes content, and one for
      # an element that holds none, such as br. Ruby takes a key that is no
      # Symbol, a splat, and forwarded arguments too, which the checker
      # refuses for named parameters. An element that HTML does not name,
      # such as price_list, takes and gives the same.
      "#{BUILDER}#%{element}" => "(*untyped, **untyped) #{BLOCK} -> #{BUFFER} | (*untyped) #{BLOCK} -> #{BUFFER}",
      "#{BUILDER}#%{void}" => "(*untyped, **untyped) #{BLOCK} -> #{BUFFER} | (*untyped) #{BLOCK} -> #{BUFFER}",
      "#{TAG}#content_tag" => "(untyped name, ?untyped content_or_options_with_block, ?untyped options, ?untyped escape) #{CAPTURE} -> #{BUFFER}",
      "#{HELPERS}::UrlHelper#link_to" => "(?untyped name, ?untyped options, ?untyped html_options) #{CAPTURE} -> #{BUFFER}",
      "#{HELPERS}::UrlHelper#button_to" => "(?untyped name, ?untyped options, ?untyped html_options) #{CAPTURE} -> #{BUFFER}",
      "#{HELPERS}::FormTagHelper#button_tag" => "(?untyped content_or_options, ?untyped options) #{CAPTURE} -> #{BUFFER}",
      "#{HELPERS}::AssetTagHelper#image_tag" => "(untyped source, ?untyped options) -> #{BUFFER}",
      "#{HELPERS}::OutputSafetyHelper#raw" => "(#{TEXT} stringish) -> #{BUFFER} | (untyped stringish) -> untyped",
      "#{HELPERS}::OutputSafetyHelper#safe_join" => "(::Array[untyped] array, ?untyped sep) -> #{BUFFER} | (untyped array, ?untyped sep) -> untyped",
      "#{HELPERS}::FormHelper#form_with" => "(?model: untyped, ?scope: untyped, ?url: untyped, ?format: untyped, **untyped options) #{BLOCK} -> #{BUFFER}"
    }.freeze

    gives SAFE, TYPES.fetch(SAFE), by: [SAFE], makes: MADE
    gives "ActiveSupport::SafeBuffer#+", TYPES.fetch("ActiveSupport::SafeBuffer#+"), by: PLUS, calls: ["ActiveSupport::SafeBuffer#concat"]
    ["concat", "safe_concat", "html_safe?", "to_s"].each do |name|
      method = "ActiveSupport::SafeBuffer##{name}"
      gives method, TYPES.fetch(method), by: [method]
    end
    gives "#{TAG}#tag", TYPES.fetch("#{TAG}#tag"), by: ["#{TAG}#tag", "#{TAG}#tag_builder", *ELEMENTS, SAFE], keeps: "@tag_builder", makes: [*MADE, BUILDER], calls: ["#{TAG}#tag_builder", *ELEMENTS]
    # The builder has a method for each element, which it makes from text.
    # Each returns what tag_string or self_closing_tag_string gives, as the
    # booted app reads from its compiled code.
    { "element" => ["tag_elements", "(?untyped content, ?escape: untyped, **untyped options)"], "void" => ["void_tag_elements", "(?escape: untyped, **untyped options)"] }.each do |key, (names, shape)|
      gives "#{BUILDER}#%{#{key}}", TYPES.fetch("#{BUILDER}#%{#{key}}"), by: [*ELEMENTS, SAFE], expands: names, compiled: %w[tag_string self_closing_tag_string],
        shape:, calls: ELEMENTS
    end
    # Any other name, as in `tag.price_list`: the builder has no method for
    # it, and its method_missing ends with tag_string. The checked files say
    # which names the app calls.
    answers "#{BUILDER}#%{accessor}", TYPES.fetch("#{BUILDER}#%{element}"), by: ["#{BUILDER}#method_missing", *ELEMENTS, SAFE], answered_by: "#{BUILDER}#method_missing",
      expands: "custom_tags", where_typed: "#{TAG}#tag"
    gives "#{TAG}#content_tag", TYPES.fetch("#{TAG}#content_tag"), by: CONTENT, keeps: "@tag_builder", makes: [*MADE, BUILDER],
      calls: ["#{TAG}#tag_builder", "#{BUILDER}#content_tag_string"]
    gives "#{HELPERS}::UrlHelper#link_to", TYPES.fetch("#{HELPERS}::UrlHelper#link_to"), by: ["#{HELPERS}::UrlHelper#link_to", *CONTENT]
    gives "#{HELPERS}::UrlHelper#button_to", TYPES.fetch("#{HELPERS}::UrlHelper#button_to"), by: ["#{HELPERS}::UrlHelper#button_to", *PREVENTED, *CONTENT],
      calls: [PREVENTED.first]
    # The same two, in the module that a newer Rails gives them. Its
    # button_to ends with form_tag, which it hands a block.
    { "link_to" => [], "button_to" => ["#{HELPERS}::FormTagHelper#form_tag", "#{HELPERS}::FormTagHelper#form_tag_with_body", *PREVENTED] }.each do |name, through|
      method = "#{HELPERS}::NavigationHelper##{name}"
      gives method, TYPES.fetch("#{HELPERS}::UrlHelper##{name}"), by: [method, *through, *CONTENT], calls: through.grep(/Helper#/), moved_from: "#{HELPERS}::UrlHelper##{name}"
    end
    gives "#{HELPERS}::FormTagHelper#button_tag", TYPES.fetch("#{HELPERS}::FormTagHelper#button_tag"), by: ["#{HELPERS}::FormTagHelper#button_tag", *CONTENT]
    gives "#{HELPERS}::AssetTagHelper#image_tag", TYPES.fetch("#{HELPERS}::AssetTagHelper#image_tag"), by: ["#{HELPERS}::AssetTagHelper#image_tag", "#{TAG}#tag", SAFE]
    # raw asks html_safe of a text that may be of a subclass of String, and
    # safe_join of what join gives, which a subclass of Array may make one.
    # So a subclass of String with an html_safe of its own takes both types
    # away. Every other body asks it of a text it writes itself.
    gives "#{HELPERS}::OutputSafetyHelper#raw", TYPES.fetch("#{HELPERS}::OutputSafetyHelper#raw"), by: ["#{HELPERS}::OutputSafetyHelper#raw", SAFE], calls: [SAFE]
    gives "#{HELPERS}::OutputSafetyHelper#safe_join", TYPES.fetch("#{HELPERS}::OutputSafetyHelper#safe_join"), by: ["#{HELPERS}::OutputSafetyHelper#safe_join", SAFE], calls: [SAFE]
    gives "#{HELPERS}::FormHelper#form_with", TYPES.fetch("#{HELPERS}::FormHelper#form_with"),
      by: ["#{HELPERS}::FormHelper#form_with", "#{HELPERS}::FormTagHelper#form_tag_html", "#{HELPERS}::FormTagHelper#form_tag_with_body", *PREVENTED, "#{TAG}#tag", *CONTENT],
      calls: ["#{HELPERS}::FormTagHelper#form_tag_html", "#{HELPERS}::FormTagHelper#form_tag_with_body", PREVENTED.first]

    # How each body ends, in the words of Lean's model: html_safe on a
    # String, a call of another method of the list whose value it gives, a
    # value that something is added to, or one of two of these.
    ENDS = {
      "html_safe" => "safe", "tag" => "safe", "content_tag" => "safe", "tag_string" => %w[call content_tag], "method_missing" => %w[call tag_string], "self_closing_tag_string" => "safe", "raw" => "safe", "safe_join" => "safe",
      "link_to" => %w[call content_tag], "button_tag" => %w[call content_tag], "image_tag" => %w[call tag],
      # prevent_content_exfiltration gives its argument, or a buffer of
      # its own with the argument added.
      "button_to" => ["either", %w[plus safe], %w[call content_tag]],
      "form_tag_html" => ["either", %w[plus safe], ["plus", %w[call tag]]],
      "form_tag_with_body" => ["either", %w[plus safe], %w[call content_tag]],
      "form_with" => ["either", %w[call form_tag_with_body], %w[call form_tag_html]]
    }.freeze

    # What the conformance must see: the class of what each call gave.
    SEEN = {
      "html_safe" => %w[buffer], "plus" => %w[buffer buffer buffer], "tag" => %w[buffer buffer builder], "elements" => %w[buffer buffer buffer buffer buffer buffer], "content_tag" => %w[buffer buffer],
      "raw" => %w[buffer buffer buffer buffer], "safe_join" => %w[buffer buffer], "link_to" => %w[buffer buffer], "button_tag" => %w[buffer buffer buffer], "image_tag" => %w[buffer],
      "button_to" => %w[buffer buffer buffer], "form_with" => %w[buffer buffer buffer]
    }.freeze

    def self.write(page)
      page.observed(**SEEN.transform_keys(&:to_sym))
    end

    # The Lean term of an end.
    def self.end_of(form)
      word, *rest = form
      case word
      when "call" then "(.call #{ENDS.keys.index(rest.first) || raise(KeyError, "no end of #{rest.first}")})"
      when "plus", "either" then "(.#{word} #{rest.map { end_of(_1) }.join(" ")})"
      else ".#{word}"
      end
    end

    # Lean decides that the reviewed bodies end as the model says, with no
    # free end, so each call that returns gives a buffer, and holds what
    # the conformance saw to it: each call of a helper gave a buffer, but
    # for tag with no name, which gave the builder.
    def self.certify(lean, report, _signatures)
      seen = report.fetch("observations")
      value = ->(given) { { "buffer" => ".buffer", "builder" => ".builder" }.fetch(given, ".other") }
      named = SEEN.keys.flat_map { |name| name == "tag" ? seen.fetch(name).first(2) : seen.fetch(name) }
      lean.decide "agrees", lean.list(ENDS.values.map { end_of(_1) }), lean.list(named.map(&value)), value.(seen.fetch("tag").last),
        about: "No helper's body has a free end, each call gave a buffer, and tag with no name gave the builder."
    end

    def self.examples(probe, _report)
      modules = TYPES.group_by { |method, _| method.split("#").first }.reject { |owner, _| owner == "String" }
      rbs = +"class ActiveSupport::SafeBuffer < ::String\nend\nclass String\n  def html_safe: () -> #{BUFFER}\nend\nmodule ActionView\nend\nmodule ActionView::Helpers\nend\n"
      modules.each do |owner, rows|
        kind = MADE_OF.include?(owner) ? "class ::#{owner}" : "module ::#{owner}"
        rbs << "#{kind}\n#{rows.map { |method, type| "  def #{format(method.split("#").last, element: "div", void: "br")}: #{type}\n" }.join}end\n"
      end
      rbs << "class Page\n#{(modules.keys.grep(/\AActionView/) - MADE_OF).map { "  include ::#{_1}\n" }.join}end\n"
      rbs = "module ActiveSupport\nend\n#{rbs}" unless rbs.include?("module ActiveSupport\n")
      probe.with(ruby: "", rbs:)
      probe.accepts "page.link_to(\"Order\", \"/orders/1\")", page: "::Page", as: BUFFER
      probe.accepts "page.image_tag(\"logo.png\") + \"!\"", page: "::Page", as: BUFFER
      probe.accepts "page.form_with(url: \"/orders\")", page: "::Page", as: "::String"
      probe.refuses "page.link_to(\"Order\", \"/orders/1\").htm_safe", page: "::Page", because: "Ruby::NoMethod"
      probe.refuses "page.tag(\"br\").htm_safe", page: "::Page", because: "Ruby::NoMethod"
      probe.refuses "page.safe_join([]).htm_safe", page: "::Page", because: "Ruby::NoMethod"
      probe.accepts "page.tag", page: "::Page", as: "::#{BUILDER}"
      probe.accepts "page.tag.div(\"Paid\", class: \"note\")", page: "::Page", as: BUFFER
      probe.accepts "page.tag.br", page: "::Page", as: BUFFER
      probe.refuses "page.tag.div(\"Paid\").htm_safe", page: "::Page", because: "Ruby::NoMethod"
      probe.accepts "page.tag(name)", page: "::Page", name: "::String?", as: "untyped"
      probe.accepts "page.raw(page)", page: "::Page", as: "untyped"
    end
  end
end
