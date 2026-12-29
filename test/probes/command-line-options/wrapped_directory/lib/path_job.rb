# frozen_string_literal: true

require "open3"
module WorkDir
  def capture2e(*args, **opts)
    opts[:chdir] = "." if opts[:chdir] == :work
    super(*args, **opts)
  end
end
Open3.singleton_class.prepend(WorkDir)
class PathJob
  def control = 1.no_such_method
  def custom = Open3.capture2e({"A"=>"1"}, "ruby", "-v", chdir: :work)
end
