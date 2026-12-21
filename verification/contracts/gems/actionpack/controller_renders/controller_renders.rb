# frozen_string_literal: true

# The contract of what a controller's render gives when it returns: the
# body it set. Abstract Controller's render ends by assigning the body
# that render_to_body made, and an assignment gives the value assigned.
# Action Controller's render_to_body gives what a renderer made (json
# turns its value into a String), else what Action View rendered, else
# the value of plain:, html:, or body:, else " ". The instrumented render
# gives what the method it calls gave. Action View's Template#render
# gives what the template's compiled method ends with, made a String
# where it is the buffer: ERB, Builder, and Raw compile to code that ends
# with the buffer, unless the template ends the method early with
# `return` or writes the buffer itself.
#
# The type has an overload for each way a render's value is settled, the
# checker's first match first. render json: gives what Action
# Controller's own renderer makes, a String wherever to_json gives one.
# plain:, html:, and body: with a String, and no layout, give that text
# and reach no file. A template, or a layout around a text, gives a
# String where every template ends with one. Any other render reaches
# the last overload, which gives untyped: a streamed render
# (stream: true), a body: of another value, inline: (whose text may end
# with `return`), another renderer's key such as xml:. sigfactory keeps
# the value of a call with an untyped argument only where every overload
# its shape reaches agrees.
# The booted app says whether a renderer is added under a key the
# overloads take, whether json: is Action Controller's own renderer and every
# to_json in the process ends with a String, and whether every template under the
# view paths of its controllers ends with a String (the plain_renders
# values); where not, that overload gives untyped. What is left to take
# for true is in the `assumes` lines. README.md beside this file says
# what it stands on.
#
# Boundary: this file writes no signature of its own: the gem ships the
# type. It loads no gem; controller_renders_conformance.rb loads Action
# Pack and Action View.

require_relative "../../../contract"

module Contracts
  class ControllerRenders < Contract
    about "A controller's render gives the String body it set when it passes json:, String values for plain:, html:, and body:, or only template options in an app whose templates end with a String; any other render is untyped."
    after "controller_results"

    stands_on "actionpack",
      "lib/abstract_controller/rendering.rb" => [
        "AbstractController::Rendering#render: rendered_body = render_to_body(options)",
        "AbstractController::Rendering#render: self.response_body = rendered_body"
      ],
      "lib/action_controller/metal/rendering.rb" => [
        "ActionController::Rendering#render: raise ::AbstractController::DoubleRenderError if response_body",
        "ActionController::Rendering#render_to_body: super || _render_in_priorities(options) || \" \""
      ],
      "lib/action_controller/metal/renderers.rb" => [
        "ActionController::Renderers#render_to_body: _render_to_body_with_renderer(options) || super",
        "ActionController::Renderers#_render_to_body_with_renderer: return send(method_name, options.delete(name), options)"
      ],
      "lib/action_controller/metal/instrumentation.rb" => [
        "ActionController::Instrumentation#render: render_output = nil",
        "ActionController::Instrumentation#render: render_output"
      ],
      "lib/action_controller/metal/streaming.rb" => [
        "ActionController::Streaming#_render_template: if options.delete(:stream)"
      ]
    stands_on "actionview",
      "lib/action_view/rendering.rb" => [
        "ActionView::Rendering#render_to_body: _render_template(options)",
        "ActionView::Rendering#_normalize_args: key = action.include?(?/) ? :template : :action",
        "ActionView::Rendering#_process_render_template_options: options[:prefixes] ||= _prefixes"
      ],
      "lib/action_view/renderer/partial_renderer.rb" => [
        "ActionView::PartialRenderer#find_template: prefixes = path.include?(?/) ? [] : @lookup_context.prefixes"
      ],
      "lib/action_view/view_paths.rb" => [
        "ActionView::ViewPaths#_prefixes: self.class._prefixes",
        "ActionView::ViewPaths#lookup_context: ActionView::LookupContext.new(self.class._view_paths, details_for_lookup, _prefixes)"
      ],
      "lib/action_view/layouts.rb" => [
        "ActionView::Layouts#_layout_for_option: when String     then _normalize_layout(name)",
        'ActionView::Layouts#_normalize_layout: value.is_a?(String) && !value.match?(/\blayouts/) ? "layouts/#{value}" : value',
        "ActionView::Layouts#_default_layout: _normalize_layout(value)",
        'ActionView::Layouts::ClassMethods#_write_layout_method: prefixes = /\blayouts/.match?(_implied_layout_name) ? [] : ["layouts"]'
      ],
      "lib/action_view/template.rb" => [
        "ActionView::Template#render: result.is_a?(OutputBuffer) ? result.to_s : result"
      ],
      "lib/action_view/template/handlers/erb.rb" => [
        "ActionView::Template::Handlers::ERB#call: self.class.erb_implementation.new(erb, options).src"
      ],
      "lib/action_view/template/handlers/erb/erubi.rb" => [
        'ActionView::Template::Handlers::ERB::Erubi#initialize: properties[:postamble]  ||= "#{properties[:bufvar]}"'
      ],
      "lib/action_view/template/handlers/builder.rb" => [
        'ActionView::Template::Handlers::Builder#call: "output_buffer.to_s"'
      ],
      "lib/action_view/template/handlers/raw.rb" => [
        'ActionView::Template::Handlers::Raw#call: "#{source.inspect}.html_safe;"'
      ]
    at_run_time "ActionController::Renderers::RENDERERS", guarded: "the booted app holds no renderer but json under a key the overloads take " \
      "(the plain_renders values), so a render through them reaches no other renderer; where it holds one, render keeps the skeleton's type"
    at_run_time "ActionView::Template.template_handler_extensions", guarded: "the booted app compiles every template under the view paths of its controllers " \
      "with the handler registered for it and reads that the Ruby ends with Action View's buffer, with the text of the file, or with Jbuilder's target! " \
      "(the plain_renders values); where not, a render of a template gives untyped"
    observed_by "controller_renders_conformance"
    assumes "no gem mixes a module into a controller after the app booted that defines render; what the app's own code may mix in or define later, the gem asks the checked code on each run (closed: true)"
    assumes "no helper of a gem replaces the view's buffer by a name it computes, and none of its methods calls code outside its file that does; the booted app reads the app's own files and the files of the gems' helpers for one that names the buffer (the plain_renders and controller_renders values)"
    assumes "no code outside a helper calls a method of a view, or runs a text on one, by a name it computes with a value; one in a helper is read at boot and leaves a render of a template untyped"
    assumes "no gem adds a view path to a controller or changes its lookup context after the app booted; the app's own Ruby files are read at boot for a call that may (the plain_renders and controller_renders values)"
    assumes "a view path that a file of the app adds after boot by a name it computes is a folder of the app's own root, outside node_modules, tmp, log, and storage; every template there is read at boot"
    assumes "a template handler compiles a file to the same Ruby each time"
    assumes "to_json gives a String where Ruby's json, psych, delegate, or ipaddr, or Active Support defines it, and JSON.generate, JSON.dump, and JSON.pretty_generate do; every other to_json the process holds is read at boot, and one that may end with another value leaves render json: untyped (the plain_renders values)"
    assumes "no layout method or Proc of a controller gives a template object of its own in place of a name"

    # The keys the overload of a template takes. A render that passes
    # another key, stream: true among them, or a hash the text does not
    # spell, reaches only the last overload, which gives untyped. plain:,
    # html:, and body: take a String, so the body render_to_body gives
    # back is that String; body: nil gives " ".
    OPTIONS = "?action: untyped, ?template: untyped, ?partial: untyped, ?plain: ::String, ?html: ::String, " \
              "?body: ::String?, ?status: untyped, ?layout: untyped, ?formats: untyped, ?content_type: untyped, ?locals: untyped, ?location: untyped"
    # The keys of a render that reaches no template: a renderer answers
    # json: before Action View is asked, whatever the layout, and a text
    # takes a layout only where layout: is given.
    HEADERS = "?status: untyped, ?content_type: untyped, ?location: untyped"
    JSON = "(json: untyped, #{HEADERS}, ?layout: untyped, ?callback: untyped, ?only: untyped, ?except: untyped, ?include: untyped, ?methods: untyped, ?root: untyped) -> %{json}"
    TEXTS = "(plain: ::String, #{HEADERS}) -> ::String | (html: ::String, #{HEADERS}) -> ::String | (body: ::String?, #{HEADERS}) -> ::String"
    TYPE = "#{JSON} | #{TEXTS} | (?(::String | ::Symbol) template, #{OPTIONS}) -> %{rendered} | (*untyped, **untyped) -> untyped"

    gives "ActionController::Instrumentation#render", TYPE,
      by: ["ActionController::Instrumentation#render", "ActionController::Rendering#render", "AbstractController::Rendering#render",
           "ActionController::Rendering#render_to_body", "ActionController::Renderers#render_to_body", "ActionController::Renderers#_render_to_body_with_renderer", "ActionView::Rendering#render_to_body",
           "ActionView::Rendering#_render_template", "ActionController::Streaming#_render_template", "ActionView::Template#render"],
      expands: "plain_renders", closed: true

    # Where some template does not end with the buffer, the booted app
    # lists each controller whose renders reach none of those templates
    # (the controller_renders values): a template named by a literal
    # without a `/` is looked up under the prefixes of the controller's
    # class (Rendering#_normalize_args,
    # Rendering#_process_render_template_options, ViewPaths#_prefixes,
    # PartialRenderer#find_template), and a layout given as a String,
    # or the default one, under a name that holds `layouts`
    # (Layouts#_layout_for_option, Layouts#_normalize_layout,
    # Layouts#_default_layout, Layouts::ClassMethods#_write_layout_method).
    # So the first overload takes a template or a partial only by the
    # literals the app filled in, the names of the files under those
    # prefixes, and no template: or layout Proc, which name a template
    # anywhere.
    NAMED_OPTIONS = "?action: (%{templates}), ?partial: (%{partials}), ?plain: ::String, ?html: ::String, ?body: ::String?, ?status: untyped, " \
                    "?layout: (::String | bool | :default | nil), ?formats: untyped, ?content_type: untyped, ?locals: untyped, ?location: untyped"
    NAMED_TYPE = "#{JSON} | #{TEXTS} | (?(%{templates}) template, #{NAMED_OPTIONS}) -> ::String | (*untyped, **untyped) -> untyped"

    gives "%{controller}#render", NAMED_TYPE,
      by: ["ActionController::Instrumentation#render", "ActionController::Rendering#render", "AbstractController::Rendering#render",
           "ActionController::Rendering#render_to_body", "ActionController::Renderers#render_to_body", "ActionController::Renderers#_render_to_body_with_renderer", "ActionView::Rendering#render_to_body",
           "ActionView::Rendering#_render_template", "ActionController::Streaming#_render_template", "ActionView::Template#render",
           "ActionView::Rendering#_normalize_args", "ActionView::Rendering#_process_render_template_options", "ActionView::ViewPaths#_prefixes",
           "ActionView::ViewPaths#lookup_context", "ActionView::PartialRenderer#find_template", "ActionView::Layouts#_layout_for_option",
           "ActionView::Layouts#_normalize_layout", "ActionView::Layouts#_default_layout"],
      expands: "controller_renders", answered_by: "ActionController::Instrumentation", closed: true,
      calls: ["ActionView::ViewPaths#_prefixes", "ActionView::ViewPaths#lookup_context", "ActionView::Layouts#_layout_for_option",
              "ActionView::Layouts#_normalize_layout", "ActionView::Layouts#_default_layout"]

    # What the conformance must see: the class of what each render gave,
    # and whether it is the body of the response.
    SEEN = { "plain" => ["String", true], "html" => ["ActiveSupport::SafeBuffer", true], "json" => ["String", true], "callback" => ["String", true],
             "inline" => ["ActiveSupport::SafeBuffer", true], "nothing" => ["String", true],
             "named" => ["ActiveSupport::SafeBuffer", true], "action" => ["ActiveSupport::SafeBuffer", true],
             "partial" => ["ActiveSupport::SafeBuffer", true] }.freeze

    def self.write(page)
      page.observed(**SEEN.transform_keys(&:to_sym))
    end

    # Lean holds what the conformance saw to the model: each render gave
    # a String that is the response's body. The rows are the keys of
    # SEEN, so a row the conformance did not hand over stops here. A
    # class other than String and SafeBuffer is written as another
    # class, so Lean refuses it rather than Ruby.
    CLASSES = { "String" => "string", "ActiveSupport::SafeBuffer" => "safe_buffer" }.freeze

    def self.certify(lean, report, _signatures)
      seen = report.fetch("observations")
      rows = SEEN.keys.map do |name|
        given, body = seen.fetch(name)
        lean.tuple(lean.tag(CLASSES.fetch(given, "other")), body == true ? "true" : "false")
      end
      lean.decide "agrees", lean.list(rows), about: "Each render gave a String that is the response's body."
    end

    def self.examples(probe, _report)
      rbs = "class Desk\n  include ActionController::Instrumentation\nend\n" \
            "module ActionController\n  module Instrumentation\n    def render: #{format(TYPE, json: "::String", rendered: "::String")}\n  end\nend\n"
      probe.with(ruby: "", rbs:)
      probe.accepts "desk.render(plain: \"ok\")", desk: "::Desk", as: "::String"
      # An untyped value passes for any type, so a refusal shows the String
      # and an Integer that passes shows untyped.
      probe.refuses "desk.render(:show, status: 422)", desk: "::Desk", as: "::Integer"
      probe.accepts "desk.render(json: {}, stream: true)", desk: "::Desk", as: "::Integer"
      probe.refuses "desk.render(json: { a: 1 }, status: 422)", desk: "::Desk", as: "::Integer"
      probe.accepts "desk.render(xml: {})", desk: "::Desk", as: "::Integer"
      probe.accepts "desk.render(body: 1)", desk: "::Desk", as: "::Integer"
      # inline: compiles its text as a template, which `return` can end.
      probe.accepts "desk.render(inline: \"<% return 5 %>\")", desk: "::Desk", as: "::Integer"
      probe.refuses "desk.render(plain: \"ok\").nothing", desk: "::Desk", because: "Ruby::NoMethod"
    end
  end
end
