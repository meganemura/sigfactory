module Net2; class HTTP; TIMEOUT = "lib"; end; class Plain; end; end
module Shared
  TIMEOUT = 5
  class Net2::HTTP; def one = TIMEOUT; end
  class Low < Net2::HTTP; def two = TIMEOUT; end
  module Kept; TIMEOUT = 6; end
end
class Late < Net2::HTTP; include Shared::Kept; def three = TIMEOUT; def self.four = TIMEOUT; end
Net2::HTTP.include(Shared::Kept)
class Net2::HTTP; def five = TIMEOUT; end
p reopened: Net2::HTTP.new.one, nested_below: Shared::Low.new.two, mixed_below: Late.new.three, late: Net2::HTTP.new.five, path: Net2::HTTP::TIMEOUT, self_class: Late::TIMEOUT
module Lib3; module Helper; TIMEOUT = "lib"; end; end
module AppHelper; TIMEOUT = 5; end
view = Class.new { include AppHelper; include Lib3::Helper }
view.module_eval("def page = TIMEOUT")
p view: view.new.page
