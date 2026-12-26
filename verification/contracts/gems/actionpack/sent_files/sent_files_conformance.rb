# frozen_string_literal: true

# Sends this file from a controller of its own, with and without options,
# and a file that is not there. It hands the contract the class of what each
# call gave and whether the response streams that object. It also shows why
# the contract reads through the controller's response: one that the app
# puts there decides what send_file gives.

require_relative "../../../conformance"

Contracts::Conformance.run("sent_files", plan: :required) do |check|
  require "action_controller"
  require "action_dispatch/testing/test_request"

  controller = lambda do |response = ActionDispatch::Response.new|
    instance = ActionController::Base.new
    instance.set_request!(ActionDispatch::TestRequest.create)
    instance.set_response!(response)
    instance
  end
  sent = lambda do |path, **options|
    instance = controller.()
    given = instance.send(:send_file, path, options)
    [given.class.name, given.equal?(instance.response.stream)]
  rescue ActionController::MissingFile => error
    [error.class.name, false]
  end

  seen = check.observing do
    loud = Class.new(ActionDispatch::Response) { def send_file(_path) = 7 }
    check.holds("a response of another class decides what send_file gives") { controller.(loud.new).send(:send_file, __FILE__) == 7 }
    { plain: sent.(__FILE__), typed: sent.(__FILE__, type: "text/plain", disposition: "inline"), missing: sent.("#{__FILE__}.none") }
  end
  check.saw(**seen)
end
