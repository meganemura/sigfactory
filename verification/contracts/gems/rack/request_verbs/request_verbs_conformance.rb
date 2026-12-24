# frozen_string_literal: true

# Asks the bundle's own Rails for the verb of a request of each verb, and
# hands the contract the questions that gave true, whether each gave true or
# false itself, and whether Rails refused a verb that is no String.

require_relative "../../../conformance"

Contracts::Conformance.run("request_verbs", application: false, plan: :required) do |check|
  require "action_controller"
  verbs = %w[get head post put patch delete options trace]
  questions = verbs.map { :"#{_1}?" }
  request = ->(verb) { ActionDispatch::Request.new("REQUEST_METHOD" => verb, "rack.input" => StringIO.new) }
  check.holds("Rack answers each question, and takes no arguments") do
    questions.all? { ActionDispatch::Request.instance_method(_1).then { |asked| asked.owner == Rack::Request::Helpers && asked.parameters.empty? } }
  end

  seen = check.observing do
    bools = true
    yes = verbs.to_h do |verb|
      # A request of its own for each question, since it keeps the verb.
      gave = questions.map { |question| request.(verb.upcase).public_send(question) }
      bools &&= gave.all? { _1.equal?(true) || _1.equal?(false) }
      [verb, questions.zip(gave).select(&:last).map { _1.first.to_s }]
    end
    refused = [:GET, 1, Object.new].all? do |verb|
      request.(verb).get?
      false
    rescue ActionController::UnknownHttpMethod
      true
    end
    { yes:, bools:, refused: }
  end
  check.saw(**seen)
end
