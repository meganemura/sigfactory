class ParcelsController < ActionController::Base
  def cached = request.delete_header(ActionDispatch::Flash::KEY)
  def show = flash.nwo
  def other = "ok".nwo
end
