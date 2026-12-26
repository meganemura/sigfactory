# frozen_string_literal: true

# Hands methods of Rails values that answer all that a row of the contract
# names, all but one of the names, and nothing beside what every object
# has, and says which calls came back. It draws routes of its own and
# keeps a table of its own in memory.

require "tempfile"
require_relative "../../../conformance"

module SigfactoryHandedValues; end

Contracts::Conformance.run("handed_values", database: :memory, plan: :required) do |check|
  require "action_controller"
  require "action_dispatch/testing/test_request"

  # A value that hands on the named methods to an object, and has no other
  # beside those of every object.
  only = lambda do |object, *names|
    Object.new.tap { |value| names.each { |name| value.define_singleton_method(name) { |*args, **options| object.public_send(name, *args, **options) } } }
  end
  plain = Object.new
  unnamed = Object.new.tap { |value| value.singleton_class.undef_method(:to_param) }

  check.table(:sigfactory_handed_values_parcels) { |t| t.string :label }
  parcel = SigfactoryHandedValues.const_set(:Parcel, Class.new(ActiveRecord::Base) { self.table_name = "sigfactory_handed_values_parcels" })
  verifier = ActiveSupport::MessageVerifier.new("a secret of the conformance")
  parcel.signed_id_verifier = ActiveSupport::MessageVerifier.new("another one", digest: "SHA256", serializer: JSON) if parcel.respond_to?(:signed_id_verifier=)

  routes = ActionDispatch::Routing::RouteSet.new
  routes.draw { get "parcels/:id/of/:shelf" => "parcels#show", as: :parcel }
  helpers = routes.url_helpers
  view = ActionView::Base.empty
  controller = lambda do |&block|
    klass = Class.new(ActionController::Base) { define_method(:show, &block) }
    instance = klass.new
    instance.set_request!(ActionDispatch::TestRequest.create)
    instance.set_response!(ActionDispatch::Response.new)
    instance.show
  end

  seen = check.observing do
    record = parcel.create!(label: "a")
    file = Tempfile.create("parcel")
    signed = verifier.generate("a parcel")
    id = record.signed_id
    message = ->(text) do
      names = { "no_valid_encoding" => :valid_encoding?, "no_length" => :length, "no_index" => :[] }
      { "whole" => only.(text, *names.values), "nil" => nil, "plain" => plain }.merge(names.transform_values { |name| only.(text, *(names.values - [name])) })
    end
    calls = {
      "sanitize" => [->(value) { view.sanitize(value) }, { "whole" => "<b>a</b>", "nil" => nil, "false" => false, "plain" => plain }],
      "status" => [->(value) { controller.call { render plain: "a", status: value } }, { "symbol" => :created, "whole" => only.("404", :to_i), "nil" => nil, "false" => false, "plain" => plain }],
      "send_file" => [->(value) { controller.call { send_file value } },
                      { "text" => file.path, "whole" => only.(file, :to_path), "string_like" => only.(file.path, :to_str), "nil" => nil, "plain" => plain }],
      "image_tag" => [->(value) { view.image_tag("https://example.org/a.png", value) }, { "whole" => only.({ "alt" => "a" }, :symbolize_keys), "nil" => nil, "plain" => plain }],
      "dom_id" => [->(value) { view.dom_id(value) },
                   { "class" => parcel, "whole" => only.(record, :to_model), "keyed" => only.(record, :to_key, :model_name), "nil" => nil, "false" => false, "plain" => plain }],
      "verify" => [->(value) { verifier.verify(value) }, message.(signed)],
      "find_signed" => [->(value) { parcel.find_signed!(value) }, message.(id)],
      "file_field" => [->(value) { view.file_field_tag(value) }, { "plain" => plain, "nil" => nil, "list" => [plain], "table" => { plain => plain } }],
      # An option takes the way through the general path, below.
      "route" => [->(value) { helpers.parcel_path(value, "b") }, { "plain" => plain, "nil" => nil, "list" => [plain], "no_to_param" => unnamed }]
    }
    found = calls.flat_map do |call, (run, values)|
      values.map do |name, value|
        run.call(value)
        ["#{call} #{name}", true]
      rescue NoMethodError => e
        # Any other receiver is a fault of this file.
        raise unless e.receiver.equal?(value)

        ["#{call} #{name}", false]
      rescue TypeError, ArgumentError, ActionController::UrlGenerationError, ActiveSupport::MessageVerifier::InvalidSignature
        ["#{call} #{name}", false]
      end
    end.to_h
    helpers.parcel_path(plain, "b", side: "c")
    helpers.parcel_path("a", "b", anchor: plain)
    found.merge("route general" => true, "anchor plain" => true)
  ensure
    file&.close
    File.unlink(file.path) if file
  end
  check.holds("a value that answers all that a row names comes back") { seen.all? { |name, back| back || !name.end_with?(" whole") } }
  check.saw(**seen)
end
