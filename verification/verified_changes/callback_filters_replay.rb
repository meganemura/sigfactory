# frozen_string_literal: true

require "action_controller"

class ParentController < ActionController::Base
  before_action :load, only: [:show, :edit]
  def show
    render plain: (@events || []).join(",")
  end
  alias edit show
  alias index show

  private

  def load
    (@events ||= []) << "load"
  end
end

class ChildController < ParentController
  skip_before_action :load, only: :edit
  prepend_before_action :reset, except: :index

  private

  def reset
    @events = ["reset"]
  end
end

{ show: "reset,load", edit: "reset", index: "" }.each do |action, expected|
  status, _, body = ChildController.action(action).call(Rack::MockRequest.env_for("/"))
  result = +""
  body.each { |chunk| result << chunk }
  body.close if body.respond_to?(:close)
  raise "unexpected filter order" unless status == 200 && result == expected
end
puts "Three dispatch traces agree."
