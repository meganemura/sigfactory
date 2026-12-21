# frozen_string_literal: true

require "action_controller"

module First
  extend ActiveSupport::Concern
  included do
    before_action :first
  end

  def first
    @trace << "first"
  end
end

module Second
  extend ActiveSupport::Concern
  included do
    before_action :second
  end

  def second
    @trace = ["second"]
  end
end

class BaseController < ActionController::Base
  include First, Second
end

class ChildController < BaseController
  include Second
  def show
    render plain: @trace.join(",")
  end
end

callbacks = ChildController._process_action_callbacks.map(&:filter).select { %i[first second].include?(_1) }
raise unless callbacks == %i[second first]
status, _, body = ChildController.action(:show).call(Rack::MockRequest.env_for("/"))
text = +""
body.each { |chunk| text << chunk }
body.close if body.respond_to?(:close)
raise unless status == 200 && text == "second,first"
puts "Registration and execution agree across inheritance and repeated inclusion."
