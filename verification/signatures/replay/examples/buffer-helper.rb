require 'active_support'
require 'active_support/core_ext/string/inflections'
require 'active_support/core_ext/string/access'
require 'active_support/core_ext/string/output_safety'
class BufferText < ActiveSupport::SafeBuffer
 private
 def string_into_safe_buffer(*) = 42
end
p ActiveSupport.version.to_s
p %i[dup to_s to_str [] gsub].map{|m|BufferText.instance_method(m).owner}
[ActiveSupport::SafeBuffer,BufferText].each do |k|
 s=k.new("Orders::Item")
 p [s.to_s.equal?(s),s.demodulize,s.first,s.last,s.at(0),s.to(3),s.from(0)]
end
