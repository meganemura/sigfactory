# frozen_string_literal: true

# Calls render on a controller of its own with plain:, html:, json:,
# inline:, and an empty body, and on a controller with a view path of
# its own with a template and a partial named without a `/`, and hands
# the contract the class of what each gave and whether it is the
# response's body.

require_relative "../../../conformance"

Contracts::Conformance.run("controller_renders", plan: :required) do |check|
  require "action_controller"
  require "action_view"
  require "action_dispatch/testing/test_request"
  require "fileutils"
  require "tmpdir"

  run = lambda do |options|
    instance = ActionController::Base.new
    instance.set_request!(ActionDispatch::TestRequest.create)
    instance.set_response!(ActionDispatch::Response.new)
    given = instance.render(**options)
    [given.class.name, given == instance.response_body.join]
  end

  # A template named without a `/` is the one under the prefix of the
  # controller's class, not one of the same name under another folder.
  Object.const_set(:SigfactoryParcelsController, Class.new(ActionController::Base))
  named = lambda do |*arguments|
    instance = SigfactoryParcelsController.new
    instance.set_request!(ActionDispatch::TestRequest.create)
    instance.set_response!(ActionDispatch::Response.new)
    given = instance.render(*arguments)
    [given.class.name, given == instance.response_body.join, given.to_s]
  end

  seen = check.observing do
    # TemplateRenderer calls a supplied template directly, even a String
    # with its own render method. Its body need not be a String.
    custom = Class.new(String) do
      def format = :html
      def identifier = "parcel"
      def render(*) = ["parcel"]
    end
    check.holds("a template object can give an Array") do
      named.(template: custom.new, layout: false).first == "Array"
    end

    found = {
      "plain" => run.(plain: "ok"), "html" => run.(html: "<b>ok</b>".html_safe), "json" => run.(json: { "a" => 1 }),
      "inline" => run.(inline: "<%= 1 + 1 %>"), "nothing" => run.(body: nil)
    }
    Dir.mktmpdir do |folder|
      { "sigfactory_parcels/show.html.erb" => "shown", "sigfactory_parcels/_row.html.erb" => "row", "other/show.html.erb" => "other" }.each do |name, text|
        FileUtils.mkdir_p(File.dirname(File.join(folder, name)))
        File.write(File.join(folder, name), text)
      end
      SigfactoryParcelsController.prepend_view_path(folder)
      texts = {}
      { "named" => [:show], "action" => [{ action: "show" }], "partial" => [{ partial: "row" }] }.each do |key, arguments|
        name, body, text = named.(*arguments)
        found[key] = [name, body]
        texts[key] = text
      end
      check.holds("a name without a / renders the template under the controller's prefix") { texts == { "named" => "shown", "action" => "shown", "partial" => "row" } }
    end
    check.holds("each render gives a String, the body it set") { found.values.all? { |name, body| Object.const_get(name) <= String && body } }
    found
  end
  check.saw(**seen.transform_keys(&:to_sym))
end
