# frozen_string_literal: true

# Calls Turbo's helpers that write an element on a view of its own.
#
# It loads the helpers of the installed turbo-rails into stand-in modules
# and never requires turbo-rails, which needs a booted application. The
# signed name of a stream is made up, since the app's secret makes it.
#
# Boundary: it renders no template and touches no file.

require_relative "../../../conformance"

Contracts::Conformance.run("turbo_elements", on: :archives, dependencies_of: %w[actionview turbo-rails]) do |check|
  require "active_support/all"
  require "action_view"

  turbo = Gem.loaded_specs.fetch("turbo-rails").full_gem_path
  Object.const_set(:Turbo, Module.new { def self.current_request_id = "4f" })
  Turbo.const_set(:Streams, Module.new)
  Turbo.const_set(:StreamsChannel, Class.new { def self.signed_stream_name(names) = names.join(":") })
  %w[frames_helper streams/action_helper streams_helper].each { load File.join(turbo, "app/helpers/turbo/#{_1}.rb") }

  # The view answers url_for, as one with a controller does.
  view_class = Class.new(ActionView::Base.with_empty_template_cache) do
    include Turbo::FramesHelper, Turbo::StreamsHelper, Turbo::Streams::ActionHelper
    def url_for(source) = source.to_s
  end
  view = view_class.new(ActionView::LookupContext.new([]), {}, nil)
  # What dom_id asks of a record.
  cart = Struct.new(:model_name, :to_key) { def to_model = self }.new(Struct.new(:param_key).new("cart"), [7])
  kind = ->(given) { given.instance_of?(ActiveSupport::SafeBuffer) ? "buffer" : given.class.name.to_s }
  frames = actions = refresh = source = nil
  check.observing do
    frames = [view.turbo_frame_tag(:cart), view.turbo_frame_tag("cart", "side", src: "/cart", target: "_top"), view.turbo_frame_tag(cart, data: { a: 1 }), view.turbo_frame_tag(:cart) { 7 }]
    actions = [
      view.turbo_stream_action_tag(:replace, target: "cart", template: "<b>"), view.turbo_stream_action_tag("append", targets: ".row", template: nil),
      view.turbo_stream_action_tag(:scroll, animation: "fade"), view.turbo_stream_action_tag(:remove, target: cart)
    ]
    refresh = view.turbo_stream_refresh_tag
    source = view.turbo_stream_from("cart", :side)
  end
  check.holds("each helper writes the element of its name") do
    frames.all? { _1.start_with?("<turbo-frame ") } && actions.all? { _1.start_with?("<turbo-stream ") } &&
      refresh.start_with?("<turbo-stream ") && source.start_with?("<turbo-cable-stream-source ")
  end
  check.saw(frames: frames.map(&kind), actions: actions.map(&kind), refresh: kind.(refresh), source: kind.(source))
end
