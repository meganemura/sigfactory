# Runs each controller's actions with and without a parameter, and prints
# every class that zone_name gave there. SHOP=<copy of the shop> once the
# files are written: bin/rails runner real.rb
require "rack/mock"
load ENV.fetch("FORMS")
FORMS.each_key do |name|
  seen = []
  begin
    one = Object.const_get("#{name}Controller")
    trace = TracePoint.new(:return) { |t| seen << t.return_value.class if t.method_id == :zone_name && t.self.is_a?(one) }
    trace.enable do
      %w[show index other].each { |action| ["/", "/?a=1"].each { |path| one.action(action).call(Rack::MockRequest.env_for(path)) rescue nil } }
    end
  rescue Exception => e
    seen << "#{e.class}: #{e.message[0, 80]}"
  end
  puts "#{name.ljust(16)} #{seen.uniq.join(" ")}"
end
