# frozen_string_literal: true

require "action_controller"

class RootController < ActionController::Base
  before_action :load_record

  def show
    @record ? "loaded" : "missing"
  end

  def index
    render plain: show
  end

  private

  def load_record
    if params[:ready] == "yes"
      @record = Object.new
    elsif params[:stop] == "yes"
      head :no_content
    end
  end
end

raise unless RootController.new.show == "missing"
{ "ready=yes" => [200, "loaded"], "stop=yes" => [204, ""], "" => [200, "missing"] }.each do |query, expected|
  status, _, body = RootController.action(:index).call(Rack::MockRequest.env_for("/?#{query}"))
  text = +""
  body.each { |chunk| text << chunk }
  body.close if body.respond_to?(:close)
  raise "unexpected callback outcome" unless [status, text] == expected
end
puts "Direct, initialized, halted and fallthrough outcomes agree."
