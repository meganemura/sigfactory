# frozen_string_literal: true

# The contract of what methods of Rails ask of a value that they are
# handed: `sanitize(html)` calls `empty?` on it, and the helper of a named
# route asks an argument for nothing that some object lacks. README.md
# beside this file says what each row stands on.
#
# Boundary: this file reads what the conformance saw. It writes no
# signature: the gem types a parameter that every run of a method of the
# app hands to one of these places. It loads no gem;
# handed_values_conformance.rb runs the methods on the bundle's own Rails.

require_relative "../../../contract"

module Contracts
  class HandedValues < Contract
    about "What a method of Rails calls on the value it is handed at a place in every run that comes back, or that it asks the value for nothing that some object lacks."

    stands_on "actionpack",
      "lib/action_controller/metal/instrumentation.rb" => [
        "ActionController::Instrumentation#render: ActiveSupport::Benchmark.realtime(:float_millisecond) { render_output = super }",
        "ActionController::Instrumentation#send_file: options.merge(path: path)) do"
      ],
      "lib/action_controller/metal/rendering.rb" => [
        "ActionController::Rendering#render: raise ::AbstractController::DoubleRenderError if response_body",
        "ActionController::Rendering#_normalize_options: options[:status] = ActionDispatch::Response.rack_status_code(options[:status])"
      ],
      "lib/abstract_controller/rendering.rb" => [
        # Rails after 8.1 hands the block to render_to_body.
        [["AbstractController::Rendering#render: options = _normalize_render(*args, &block)"],
         ["AbstractController::Rendering#render: options = _normalize_render(*args)"]],
        "AbstractController::Rendering#_normalize_render: _normalize_options(options)"
      ],
      "lib/action_dispatch/http/response.rb" => [
        "ActionDispatch::Response::<<self#rack_status_code: Rack::Utils.status_code(status)"
      ],
      "lib/action_controller/metal/data_streaming.rb" => [
        "ActionController::DataStreaming#send_file: raise MissingFile, \"Cannot read file \#{path}\" unless File.file?(path) && File.readable?(path)"
      ],
      "lib/action_dispatch/routing/route_set.rb" => [
        "ActionDispatch::Routing::RouteSet::NamedRouteCollection#define_url_helper: helper.call(self, name, args, options, url_strategy)",
        "ActionDispatch::Routing::RouteSet::NamedRouteCollection::UrlHelper#call: hash = handle_positional_args(controller_options,",
        "ActionDispatch::Routing::RouteSet::NamedRouteCollection::UrlHelper#handle_positional_args: result[param] = arg if param",
        "ActionDispatch::Routing::RouteSet::NamedRouteCollection::UrlHelper::OptimizedUrlHelper#call: url_strategy.call options",
        "ActionDispatch::Routing::RouteSet::NamedRouteCollection::UrlHelper::OptimizedUrlHelper#parameterize_args: value = args[i].to_param",
        "ActionDispatch::Routing::RouteSet#url_for: route_with_params = generate(route_name, path_options, recall)",
        "ActionDispatch::Routing::RouteSet::Generator#normalize_options!: options[:controller]   = options[:controller].to_s",
        "ActionDispatch::Routing::RouteSet::Generator#use_recall_for: if @recall[key] && (!@options.key?(key) || @options[key] == @recall[key])"
      ],
      "lib/action_dispatch/journey/formatter.rb" => [
        "ActionDispatch::Journey::Formatter#generate: parameterized_parts = extract_parameterized_parts(route, options, path_parameters)",
        [["ActionDispatch::Journey::Formatter#extract_parameterized_parts: parameterized_parts[k] = v.to_param"],
         ["ActionDispatch::Journey::Formatter#extract_parameterized_parts: parameterized_parts.transform_values!(&:to_param)"]]
      ],
      "lib/action_dispatch/http/url.rb" => [
        "ActionDispatch::Http::URL::<<self#add_anchor: path << \"#\#{Journey::Router::Utils.escape_fragment(anchor.to_param)}\""
      ]
    stands_on "rack", "lib/rack/utils.rb" => ["Rack::Utils#status_code: status.to_i"]
    stands_on "actionview",
      "lib/action_view/helpers/sanitize_helper.rb" => [
        "ActionView::Helpers::SanitizeHelper#sanitize: self.class.safe_list_sanitizer.sanitize(html, options)&.html_safe"
      ],
      "lib/action_view/helpers/asset_tag_helper.rb" => ["ActionView::Helpers::AssetTagHelper#image_tag: options = options.symbolize_keys"],
      "lib/action_view/record_identifier.rb" => [
        "ActionView::RecordIdentifier#dom_id: record_id = record_key_for_dom_id(record_or_class) unless record_or_class.is_a?(Class)",
        "ActionView::RecordIdentifier#record_key_for_dom_id: key = convert_to_model(record).to_key"
      ],
      "lib/action_view/model_naming.rb" => [
        "ActionView::ModelNaming#convert_to_model: object.respond_to?(:to_model) ? object.to_model : object"
      ],
      "lib/action_view/helpers/form_tag_helper.rb" => [
        "ActionView::Helpers::FormTagHelper#file_field_tag: text_field_tag(name, nil, convert_direct_upload_option_to_url(options.merge(type: :file)))",
        [["ActionView::Helpers::FormTagHelper#text_field_tag: tag :input, { \"type\" => \"text\", \"name\" => name, \"id\" => sanitize_to_id(name), \"value\" => value }.update(options.stringify_keys)"],
         ["ActionView::Helpers::FormTagHelper#text_field_tag: tag :input, { \"type\" => \"text\", \"name\" => name, \"id\" => id, \"value\" => value }.update(options)"]],
        [["ActionView::Helpers::FormTagHelper#sanitize_to_id: name.to_s.delete(\"]\").tr(\"^-a-zA-Z0-9:.\", \"_\")"],
         ["ActionView::Helpers::FormTagHelper#sanitize_to_id: id = name.to_s.delete(\"]\")"]]
      ],
      "lib/action_view/helpers/tag_helper.rb" => [
        "ActionView::Helpers::TagHelper#tag: if name.nil?",
        [["ActionView::Helpers::TagHelper::TagBuilder#tag_options: output << tag_option(name, value, escape)",
          "ActionView::Helpers::TagHelper::TagBuilder#tag_option: value = escape ? ERB::Util.unwrapped_html_escape(value) : value.to_s"],
         ["ActionView::Helpers::TagHelper::TagBuilder#tag_options: append_tag_option(output, name, value, escape)",
          "ActionView::Helpers::TagHelper::TagBuilder#tag_option: append_tag_option(output, key, value, escape)",
          "ActionView::Helpers::TagHelper::TagBuilder#append_tag_option: value = escape ? ERB::Util.unwrapped_html_escape(value) : value.to_s"]]
      ]
    stands_on "rails-html-sanitizer", "lib/rails/html/sanitizer.rb" => [
      "Rails::HTML::Concern::ComposedSanitize#sanitize: return html if html.empty?"
    ]
    stands_on "activesupport",
      "lib/active_support/message_verifier.rb" => [
        "ActiveSupport::MessageVerifier#verify: read_message(message, **options)",
        "ActiveSupport::MessageVerifier#read_message: deserialize_with_metadata(decode(extract_encoded(message)), **options)",
        "ActiveSupport::MessageVerifier#extract_encoded: if signed.nil? || !signed.valid_encoding?",
        "ActiveSupport::MessageVerifier#separator_index_for: index = signed_message.length - digest_length_in_hex - SEPARATOR_LENGTH",
        "ActiveSupport::MessageVerifier#separator_at?: signed_message[index, SEPARATOR_LENGTH] == SEPARATOR"
      ],
      "lib/active_support/messages/rotator.rb" => [
        "ActiveSupport::Messages::Rotator#read_message: value = rotation.read_message(message, **options)"
      ]
    stands_on "activerecord",
      "lib/active_record/signed_id.rb" => [
        ["ActiveRecord::SignedId::ClassMethods#find_signed!: if id = signed_id_verifier.verify(signed_id, purpose: combine_signed_id_purposes(purpose), **options)",
         "ActiveRecord::SignedId::ClassMethods#find_signed!: if id = signed_id_verifier.verify(signed_id, purpose: combine_signed_id_purposes(purpose))"]
      ]
    stands_on "activesupport", "lib/active_support/core_ext/erb/util.rb" => [
      "ActiveSupport::CoreExt::ERBUtil#html_escape: s = s.to_s"
    ]
    at_run_time "ActionView::Helpers::SanitizeHelper.safe_list_sanitizer", guarded: "Sigfactory::Reflect.other_holders says whether a class holds one that is not Rails' own"
    at_run_time "ActiveRecord.message_verifiers", guarded: "Sigfactory::Reflect.other_holders says whether a class holds one that is not Rails' own"
    at_run_time "ActionController::Base.default_url_options", free: "both ways that a route helper takes ask an argument for to_param alone"
    # It hands each method values that answer all that the row names, all
    # but one of the names, and nothing beside what every object has.
    observed_by "handed_values_conformance"
    assumes "no module that a gem puts in front of one of these methods hands it another value, and no code puts a sanitizer or a verifier of its own into a class after the boot",
      "no code writes ActiveSupport::MessageVerifier#read_message or ERB::Util.unwrapped_html_escape again",
      "every object answers to_param and to_s, as Active Support and Ruby have it"

    ROUTE = "ActionDispatch::Routing::RouteSet::NamedRouteCollection"
    VERIFIER = "ActiveSupport::MessageVerifier"
    # Two bodies that count are not named to the app, which answers for the
    # method that a name runs first: MessageVerifier#read_message runs behind
    # Rotator's, and the html_escape that calls to_s runs by its alias. What
    # is taken for granted says so.
    READS = ["ActiveSupport::Messages::Rotator#read_message", "#{VERIFIER}#extract_encoded"].freeze
    SPLITS = ["#{VERIFIER}#separator_index_for", "#{VERIFIER}#separator_at?"].freeze
    # A signed message that is read to its end is asked for all three.
    SIGNED = ["valid_encoding?", "length", "[]"].freeze
    # An interface of the gem's own, since no library names one for them.
    NEEDS = "::Sigfactory::_Needs_"

    place "ActionView::Helpers::SanitizeHelper#sanitize", place: 0, asks: ["empty?"], passes: %w[nil false],
      by: ["ActionView::Helpers::SanitizeHelper#sanitize", "Rails::HTML::Concern::ComposedSanitize#sanitize"]
    place "ActionController::Instrumentation#render", place: "status", asks: ["::Symbol | ::_ToI"], passes: %w[nil false],
      by: ["ActionController::Instrumentation#render", "ActionController::Rendering#render", "AbstractController::Rendering#render",
           "AbstractController::Rendering#_normalize_render", "ActionController::Rendering#_normalize_options",
           "ActionDispatch::Response::<<self#rack_status_code", "Rack::Utils#status_code"]
    place "ActionController::Instrumentation#send_file", place: 0, asks: ["::String | ::_ToPath | ::_ToStr"],
      by: ["ActionController::Instrumentation#send_file", "ActionController::DataStreaming#send_file"]
    place "ActionView::Helpers::AssetTagHelper#image_tag", place: 1, asks: ["symbolize_keys"],
      by: ["ActionView::Helpers::AssetTagHelper#image_tag"]
    place "ActionView::RecordIdentifier#dom_id", place: 0, asks: ["::Class | #{NEEDS}to_model | #{NEEDS}to_key"],
      by: ["ActionView::RecordIdentifier#dom_id", "ActionView::RecordIdentifier#record_key_for_dom_id", "ActionView::ModelNaming#convert_to_model"]
    place "ActiveSupport::MessageVerifier#verify", place: 0, asks: SIGNED, by: ["#{VERIFIER}#verify", *READS, *SPLITS]
    place "ActiveRecord::SignedId::ClassMethods#find_signed!", place: 0, asks: SIGNED,
      by: ["ActiveRecord::SignedId::ClassMethods#find_signed!", "#{VERIFIER}#verify", *READS, *SPLITS]
    place "ActionView::Helpers::FormTagHelper#file_field_tag", place: 0, any: true,
      by: ["ActionView::Helpers::FormTagHelper#file_field_tag", "ActionView::Helpers::FormTagHelper#text_field_tag",
           "ActionView::Helpers::FormTagHelper#sanitize_to_id", "ActionView::Helpers::TagHelper#tag",
           "ActionView::Helpers::TagHelper::TagBuilder#tag_options", "ActionView::Helpers::TagHelper::TagBuilder#tag_option",
           "ActionView::Helpers::TagHelper::TagBuilder#append_tag_option"]
    # What the helper of every named route runs. Only the booted app names
    # the helpers, so the gem reads this row for each of them
    # (Sigfactory::LibraryPlaces::ROUTE), at each argument and the anchor.
    # nil, true, and false raise at an argument, whose to_param is empty.
    [[0, { asks: ["to_param"] }], ["anchor", { any: true }]].each do |spot, says|
      place "#{ROUTE}::UrlHelper#call", place: spot, **says,
        by: ["#{ROUTE}#define_url_helper", "#{ROUTE}::UrlHelper#call", "#{ROUTE}::UrlHelper#handle_positional_args",
             "#{ROUTE}::UrlHelper::OptimizedUrlHelper#call", "#{ROUTE}::UrlHelper::OptimizedUrlHelper#parameterize_args",
             "ActionDispatch::Routing::RouteSet#url_for", "ActionDispatch::Routing::RouteSet::Generator#normalize_options!",
             "ActionDispatch::Routing::RouteSet::Generator#use_recall_for", "ActionDispatch::Journey::Formatter#generate",
             "ActionDispatch::Journey::Formatter#extract_parameterized_parts", "ActionDispatch::Http::URL::<<self#add_anchor"]
    end

    # The calls and the values, each with whether the call comes back.
    # `whole` answers all that the row names, `plain` nothing beside what
    # every object has, `no NAME` all but that one.
    SEEN = {
      "sanitize whole" => true, "sanitize nil" => true, "sanitize false" => true, "sanitize plain" => false,
      "status symbol" => true, "status whole" => true, "status nil" => true, "status false" => true, "status plain" => false,
      "send_file text" => true, "send_file whole" => true, "send_file string_like" => true, "send_file nil" => false, "send_file plain" => false,
      "image_tag whole" => true, "image_tag nil" => false, "image_tag plain" => false,
      "dom_id class" => true, "dom_id whole" => true, "dom_id keyed" => true, "dom_id nil" => false, "dom_id false" => false, "dom_id plain" => false,
      "verify whole" => true, "verify nil" => false, "verify plain" => false,
      "verify no_valid_encoding" => false, "verify no_length" => false, "verify no_index" => false,
      "find_signed whole" => true, "find_signed nil" => false, "find_signed plain" => false,
      "find_signed no_valid_encoding" => false, "find_signed no_length" => false, "find_signed no_index" => false,
      "file_field plain" => true, "file_field nil" => true, "file_field list" => true, "file_field table" => true,
      "route plain" => true, "route nil" => false, "route list" => true, "route general" => true, "route no_to_param" => false, "anchor plain" => true
    }.freeze

    # The value of each case as HandedValues.lean names it.
    VALUES = {
      "nil" => ".empty", "false" => ".no", "plain" => "(.object [])", "list" => "(.object [])", "table" => "(.object [])", "no_to_param" => "(.object [])"
    }.freeze
    ANSWERS = {
      "route plain" => %w[to_param], "route list" => %w[to_param], "route general" => %w[to_param],
      "sanitize whole" => %w[empty?], "status symbol" => %w[Symbol], "status whole" => %w[to_i],
      "send_file text" => %w[String], "send_file whole" => %w[to_path], "send_file string_like" => %w[to_str],
      "image_tag whole" => %w[symbolize_keys], "dom_id class" => %w[Class], "dom_id whole" => %w[to_model to_key], "dom_id keyed" => %w[to_key],
      "verify whole" => SIGNED, "find_signed whole" => SIGNED,
      **%w[verify find_signed].flat_map do |call|
        { "no_valid_encoding" => "valid_encoding?", "no_length" => "length", "no_index" => "[]" }.map { |value, name| ["#{call} #{value}", SIGNED - [name]] }
      end.to_h
    }.freeze

    def self.write(page)
      page.observed(**SEEN)
    end

    # HandedValues.lean holds what the conformance saw to the rows: no call
    # came back with a value that the row does not take, and where a row
    # takes any value, each object came back.
    def self.certify(lean, report, _signatures)
      seen = report.fetch("observations")
      rows = SEEN.keys.map do |key|
        call, value = key.split
        given = ANSWERS.key?(key) ? "(.object #{lean.list(ANSWERS.fetch(key).map(&:inspect))})" : VALUES.fetch(value)
        "(.#{call}, #{given}, #{seen.fetch(key) == true})"
      end
      lean.decide "agrees", lean.list(rows),
        about: "No call came back with a value that lacks what the row of its place names, and a row that names nothing took every object."
    end
  end
end
