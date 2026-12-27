require "action_controller"
require "action_dispatch/middleware/flash"
f=ActionDispatch::Flash::FlashHash.new
[f.dup,f.clone].each{|copy| raise unless copy.now.flash.equal?(copy) }
x=f.now
[f.dup,f.clone].each{|copy| raise unless copy.now.flash.equal?(copy) && !copy.now.equal?(x)}
class Proxy
 attr_accessor :flash
end
def x.dup = Proxy.new
copy=f.dup
raise unless copy.now.is_a?(Proxy) && copy.now.flash.equal?(copy)
p [ActionPack.version.to_s,f.now.class,copy.now.class]
