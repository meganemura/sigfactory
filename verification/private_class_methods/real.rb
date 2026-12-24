load File.join(ENV.fetch("FORMS"), "forms.rb")
FORMS.each_with_index do |(name, form), i|
  n = i + 1; _, run, given = form.(n); given ||= "give#{n}"; seen = []
  t = TracePoint.new(:call) { |c| seen << c.binding.local_variable_get(:text).class if c.method_id.to_s == given && c.binding.local_variable_defined?(:text) }
  t.enable { begin; Object.const_get("Desk#{n}").run; eval(run); rescue Exception => e; seen << e.message[0, 90]; end }
  puts "#{name.ljust(38)} #{seen.uniq.inspect}"
end
