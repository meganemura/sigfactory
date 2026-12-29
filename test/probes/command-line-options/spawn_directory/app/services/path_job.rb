# frozen_string_literal: true

# Overlay for sigfactory-verdict/scripts/shop_check.rb. A result-type
# probe cannot see a new refusal on a call whose result did not change.
require "open3"

class PathJob
  def control = 1.no_such_method
  def custom = Open3.capture2e({ "A" => "1" }, "ruby", "-v", chdir: :work)
  def overwritten = Open3.capture2e({ "A" => "1" }, "ruby", "-v", chdir: nil, chdir: ".")
  def reversed = Open3.capture2e({ "A" => "1" }, "ruby", "-v", chdir: ".", chdir: nil)
end

class Symbol
  def to_path = "."
end
