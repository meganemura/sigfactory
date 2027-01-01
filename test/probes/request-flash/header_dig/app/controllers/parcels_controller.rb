class ParcelsController < ActionController::Base
  def cached = request.env.dig(ActionDispatch::Flash::KEY)
  def show = flash.nwo
  def other = "ok".nwo
end
