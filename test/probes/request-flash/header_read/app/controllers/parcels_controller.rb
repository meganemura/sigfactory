class ParcelsController < ActionController::Base
  def cached = request.get_header(ActionDispatch::Flash::KEY)
  def show = flash.nwo
  def other = "ok".nwo
end
