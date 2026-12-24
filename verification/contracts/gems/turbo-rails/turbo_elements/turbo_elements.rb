# frozen_string_literal: true

# The contract of Turbo's helpers that write an element of its own:
# turbo_frame_tag, turbo_stream_action_tag, turbo_stream_refresh_tag, and
# turbo_stream_from. Each ends with a call on Action View's tag builder for
# an element that HTML does not name, so it gives a buffer. README.md beside
# this file says what it stands on.
#
# Boundary: this file writes no signature of its own: the gem ships the
# types. It loads no gem; turbo_elements_conformance.rb loads Action View
# and the helpers of the installed turbo-rails.

require_relative "../../../contract"

module Contracts
  class TurboElements < Contract
    about "Turbo's turbo_frame_tag, turbo_stream_action_tag, turbo_stream_refresh_tag, and turbo_stream_from give an ActiveSupport::SafeBuffer."

    FRAME = "Turbo::FramesHelper#turbo_frame_tag"
    ACTION = "Turbo::Streams::ActionHelper#turbo_stream_action_tag"
    REFRESH = "Turbo::Streams::ActionHelper#turbo_stream_refresh_tag"
    FROM = "Turbo::StreamsHelper#turbo_stream_from"
    TAG = "ActionView::Helpers::TagHelper"
    BUILDER = "#{TAG}::TagBuilder"
    SAFE = "String#html_safe"

    stands_on "activesupport", "lib/active_support/core_ext/string/output_safety.rb" => ["String#html_safe: ActiveSupport::SafeBuffer.new(self)"]
    stands_on "actionview",
      "lib/action_view/helpers/tag_helper.rb" => [
        "ActionView::Helpers::TagHelper#tag: if name.nil?",
        "ActionView::Helpers::TagHelper#tag_builder: @tag_builder ||= TagBuilder.new(self)",
        "ActionView::Helpers::TagHelper::TagBuilder#method_missing: TagHelper.ensure_valid_html5_tag_name(name)",
        "ActionView::Helpers::TagHelper::TagBuilder#tag_string: content_tag_string(name, content, options, escape)",
        'ActionView::Helpers::TagHelper::TagBuilder#content_tag_string: "<#{name}#{tag_options}>#{PRE_CONTENT_STRINGS[name]}#{content}</#{name}>".html_safe'
      ]
    stands_on "turbo-rails",
      "app/helpers/turbo/frames_helper.rb" => ["Turbo::FramesHelper#turbo_frame_tag: tag.turbo_frame(**attributes.merge(id: id, src: src, target: target).compact, &block)"],
      "app/helpers/turbo/streams/action_helper.rb" => [
        "Turbo::Streams::ActionHelper#turbo_stream_action_tag: tag.turbo_stream(template, **attributes, action: action, target: target)",
        "Turbo::Streams::ActionHelper#turbo_stream_action_tag: tag.turbo_stream(template, **attributes, action: action, targets: targets)",
        # Older versions leave the key out in another way.
        ["Turbo::Streams::ActionHelper#turbo_stream_refresh_tag: turbo_stream_action_tag(:refresh, \"request-id\": request_id.presence, **attributes)",
         "Turbo::Streams::ActionHelper#turbo_stream_refresh_tag: turbo_stream_action_tag(:refresh, **{ \"request-id\": request_id }.compact, **attributes)"]
      ],
      "app/helpers/turbo/streams_helper.rb" => ["Turbo::StreamsHelper#turbo_stream_from: tag.turbo_cable_stream_source(**attributes)"]
    at_run_time "@tag_builder", guarded: "tag_builder alone writes it, with a TagBuilder. A write of the app's takes the types that read it away."
    observed_by "turbo_elements_conformance", on: :archives
    assumes "no gem gives the tag builder, or Object, a method named turbo_frame, turbo_stream, or turbo_cable_stream_source"

    BUFFER = "::ActiveSupport::SafeBuffer"
    BUILT = ["#{TAG}#tag", "#{TAG}#tag_builder", "#{BUILDER}#method_missing", "#{BUILDER}#tag_string", "#{BUILDER}#content_tag_string", SAFE].freeze
    CALLED = ["#{TAG}#tag", "#{TAG}#tag_builder"].freeze
    # A method of the element's name on the builder, or on every object,
    # answers in place of method_missing.
    NAMES = %w[tag tag_builder method_missing tag_string content_tag_string html_safe].freeze
    TYPES = {
      FRAME => "(*untyped ids, ?src: untyped, ?target: untyped, **untyped attributes) ?{ (*untyped) -> untyped } -> #{BUFFER}",
      ACTION => "(untyped action, ?target: untyped, ?targets: untyped, ?template: untyped, **untyped attributes) -> #{BUFFER}",
      REFRESH => "(?request_id: untyped, **untyped attributes) -> #{BUFFER}",
      FROM => "(*untyped streamables, **untyped attributes) -> #{BUFFER}"
    }.freeze
    { FRAME => "turbo_frame", ACTION => "turbo_stream", FROM => "turbo_cable_stream_source" }.each do |method, element|
      gives method, TYPES.fetch(method), by: [method, *BUILT], calls: CALLED, kept_names: [element, *NAMES], variables: ["@tag_builder"], makes: ["ActiveSupport::SafeBuffer"]
    end
    gives REFRESH, TYPES.fetch(REFRESH), by: [REFRESH, ACTION, *BUILT], calls: [ACTION, *CALLED], kept_names: ["turbo_stream", *NAMES], variables: ["@tag_builder"], makes: ["ActiveSupport::SafeBuffer"]

    # What each call gave: a frame with a name, a source, a record, and a
    # block; a stream action with a target, with targets, with neither, and
    # one that removes; a refresh; and a source of streams.
    SEEN = { "frames" => %w[buffer buffer buffer buffer], "actions" => %w[buffer buffer buffer buffer], "refresh" => "buffer", "source" => "buffer" }.freeze

    def self.write(page)
      page.observed(**SEEN.transform_keys(&:to_sym))
      nil
    end

    def self.certify(lean, report, _signatures)
      seen = report.fetch("observations")
      value = ->(given) { given == "buffer" ? ".buffer" : ".other" }
      lean.decide "agrees", lean.list(seen.fetch("frames").map(&value)), lean.list(seen.fetch("actions").map(&value)),
        value.(seen.fetch("refresh")), value.(seen.fetch("source")),
        about: "Each helper gave the buffer that the tag builder makes for its element."
    end

    def self.examples(probe, _report)
      probe.with(ruby: "", rbs: "module ActiveSupport\n  class SafeBuffer < ::String\n  end\nend\nclass Page\n  def turbo_frame_tag: #{TYPES.fetch(FRAME)}\n  def turbo_stream_action_tag: #{TYPES.fetch(ACTION)}\nend\n")
      probe.accepts "page.turbo_frame_tag(:cart, \"side\", src: \"/cart\", data: { a: 1 }) { 1 }", page: "::Page", as: BUFFER
      probe.accepts "page.turbo_stream_action_tag(:replace, target: \"cart\", animation: \"fade\")", page: "::Page", as: BUFFER
      probe.refuses "page.turbo_frame_tag(:cart)", page: "::Page", as: "::Integer"
    end
  end
end
