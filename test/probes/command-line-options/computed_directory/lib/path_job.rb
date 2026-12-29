# frozen_string_literal: true

# Synthetic project for sigfactory check with the open3 library.
# Dynamic spelling of a conversion must not invalidate a path.
require "open3"

class PathJob
  def control = 1.no_such_method
  def custom = Open3.capture2e({ "A" => "1" }, "ruby", "-v", chdir: :work)
  def overwritten = Open3.capture2e({ "A" => "1" }, "ruby", "-v", chdir: nil, chdir: ".")
  def reversed = Open3.capture2e({ "A" => "1" }, "ruby", "-v", chdir: ".", chdir: nil)
end

class Symbol
  define_method("to_" + "path") { "." }
end
