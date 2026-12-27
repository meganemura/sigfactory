require "action_controller"
require "action_dispatch"
r=ActionDispatch::Request
raise unless r.instance_method(:xhr?)==r.instance_method(:xml_http_request?)
[nil,"","XMLHttpRequest","xmlhttprequest","x-XMLHttpRequest","fetch"].each do |value|
 env=Rack::MockRequest.env_for("/")
 env["HTTP_X_REQUESTED_WITH"]=value if value
 x=r.new(env)
 raise unless x.xhr? == x.xml_http_request? && x.xhr? == /XMLHttpRequest/i.match?(value)
end
p [ActionPack.version.to_s,r.instance_method(:xhr?).original_name,6]
class Regexp
  def match?(*args) = :different
end
x=r.new({})
p [x.xhr?, x.xml_http_request?]
