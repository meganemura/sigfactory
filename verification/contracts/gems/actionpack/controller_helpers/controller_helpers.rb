# frozen_string_literal: true

# The contract of a controller's `helpers`, on the class and on an object:
# a view that mixes in the helpers of the controller. README.md beside this
# file says what it stands on.
#
# Boundary: this file writes no signature of its own: the gem ships the
# type, and names the view class that sigfactory writes for the controller.
# It loads no gem; controller_helpers_conformance.rb loads Action Pack and
# Action View.

require_relative "../../../contract"

module Contracts
  class ControllerHelpers < Contract
    about "A controller's helpers, on the class and on an object, gives a view that answers the controller's helpers."
    after "controller_renders"

    stands_on "actionpack", "lib/action_controller/metal/helpers.rb" => [
      "ActionController::Helpers::ClassMethods#helpers: proxy = ActionView::Base.empty",
      "ActionController::Helpers::ClassMethods#helpers: proxy.extend(_helpers)",
      "ActionController::Helpers#helpers: @_helper_proxy ||= view_context"
    ]
    stands_on "actionview", "lib/action_view/rendering.rb" => [
      "ActionView::Rendering#view_context: view_context_class.new(lookup_context, view_assigns, self)",
      "ActionView::Rendering#view_context_class: self.class.view_context_class",
      "ActionView::Rendering::ClassMethods#view_context_class: @view_context_class ||= build_view_context_class(klass, supports_path?, _routes, _helpers)",
      "ActionView::Rendering::ClassMethods#build_view_context_class: include helpers"
    ]
    at_run_time "the methods that make the view, and the helpers of the controllers below", guarded: "the gem names a controller only where the booted app answers each of these methods with Rails' own def, and no controller below it answers a name of its views with another method"
    observed_by "controller_helpers_conformance"

    VIEW = "() -> ::Sigfactory::Views::%{controller}"
    INSTANCE = ["ActionController::Helpers#helpers", "ActionView::Rendering#view_context", "ActionView::Rendering#view_context_class",
                "ActionView::Rendering::ClassMethods#view_context_class", "ActionView::Rendering::ClassMethods#build_view_context_class"].freeze

    # The view is kept in @_helper_proxy and @helper_proxy. Each member is
    # of a class the app names, so Workspace looks for the variables, not
    # keeps: here.
    gives "%{controller}#helpers", VIEW, by: INSTANCE, expands: "controller_helpers", answered_by: "ActionController::Helpers", closed: true,
      calls: ["ActionView::Rendering#view_context", "ActionView::Rendering#view_context_class", "ActionView::Rendering::ClassMethods#view_context_class",
              "ActionView::Rendering::ClassMethods#build_view_context_class"]
    gives "%{controller}::<<self#helpers", "#{VIEW}::HelperProxy", by: ["ActionController::Helpers::ClassMethods#helpers"], expands: "controller_helpers",
      answered_by: "ActionController::Helpers::ClassMethods", closed: true

    # What the conformance must see: which class each `helpers` gave below,
    # and what a helper of the controller answered on it.
    SEEN = { "object" => %w[ActionView::Base own], "class" => %w[ActionView::Base own], "below" => %w[ActionView::Base other],
             "kept" => true, "controller_of_class" => "NilClass" }.freeze

    def self.write(page)
      page.observed(**SEEN.transform_keys(&:to_sym))
      nil
    end

    def self.certify(lean, report, _signatures)
      seen = report.fetch("observations")
      rows = %w[object class below].map { seen.fetch(_1) }
      lean.decide "agrees", lean.list(rows.map { |view, answer| "(#{lean.string(view)}, #{lean.string(answer)})" }), (seen.fetch("kept") == true).to_s,
        about: "Each helpers gave a view that answers with the controller's own helper, a class below with the helper it mixes in, and a second read gave the same view."
    end

    def self.examples(probe, _report)
      probe.with(ruby: "", rbs: "class Desk\n  def helpers: () -> ::DeskView\nend\nclass DeskView\n  def badge: (untyped) -> ::String\nend\n")
      probe.accepts "desk.helpers.badge(7).bytesize", desk: "::Desk", as: "::Integer"
      probe.refuses "desk.helpers.badge(7)", desk: "::Desk", as: "::Integer"
    end
  end
end
