require "open3"
require_relative "../support/work_dir"
class PathJob
  def control = 1.no_such_method
  def custom = Open3.capture2e({"A"=>"1"}, "ruby", "-v", chdir: :work)
end
