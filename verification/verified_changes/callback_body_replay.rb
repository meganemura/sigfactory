# frozen_string_literal: true

require "action_controller"
require_relative "callback_body"

class BodyController < ActionController::Base
  before_action :setup_value
  before_action :clear_value, only: :edit

  def show
    render plain: @record.nil? ? "empty" : "loaded"
  end
  alias edit show

  private

  def setup_value
    @record = nil
    @record = Object.new
    @other = nil
  end

  def clear_value
    @record = Object.new
    @record = nil
  end
end

probe = VerifiedChanges::CallbackBody
snapshot = probe.capture(BodyController)
{ show: [:initialized, "loaded"], edit: [:unproven, "empty"] }.each do |action, (expected, output)|
  verdict = probe.infer(snapshot, probe.capture(BodyController), action, field: :@record, model: :Object)
  raise "verdict mismatch" unless verdict == expected
  status, _, body = BodyController.action(action).call(Rack::MockRequest.env_for("/"))
  text = +""
  body.each { |chunk| text << chunk }
  body.close if body.respond_to?(:close)
  raise "runtime mismatch" unless status == 200 && text == output
end
BodyController.class_eval { define_method(:setup_value) { @record = nil } }
raise unless probe.infer(snapshot, probe.capture(BodyController), :show, field: :@record, model: :Object) == :invalidated
puts "Two inferred callback outcomes agree. Replacement invalidated the snapshot."
