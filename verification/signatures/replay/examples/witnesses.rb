# Exercise Rails core extensions in isolation, without loading an app.
require "active_support/core_ext/object/inclusion"
require "active_support/core_ext/string/filters"
class Membership
  def include?(value) = :found
end
p [1.in?([1]), 1.in?(Membership.new)]
p ["abcd".truncate(1), "abcd".truncate(1, omission: [0])]
