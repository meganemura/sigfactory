require "active_support"
require "active_support/core_ext/string/inflections"
require "active_support/core_ext/string/output_safety"
require "active_support/core_ext/string/inquiry"
p [ActiveSupport.version.to_s,String.instance_method(:humanize).source_location, ActiveSupport::Inflector.method(:humanize).source_location]
n=0
["", "invoice_id", "html_api", "person", "_id", "ß_a"].flat_map{|s|[s,s.html_safe,s.inquiry]}.product([true,false],[true,false]) do |s,c,k|
 r=s.humanize(capitalize:c,keep_id_suffix:k){ raise "unexpected yield" }
 raise unless r.is_a?(String) && !r.equal?(s)
 n+=1
end
p n
ActiveSupport::Inflector.inflections do |rules|
 rules.human(/_cnt\z/,"_count")
 rules.acronym("API")
end
p ["invoice_id".humanize, "invoice_id".humanize(keep_id_suffix:true,capitalize:false), "api_cnt".humanize]
class Weird < String
 def to_s = :changed
end
begin
 p Weird.new("hi").humanize
rescue => e
 p e.class
end
class << ActiveSupport::Inflector; def humanize(*) = 42
end
p "hello".humanize
