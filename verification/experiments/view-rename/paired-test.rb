require 'json'
want={}
index=-1
File.foreach('/cache/auto-refs') do |line|
 r=JSON.parse(line)
 next unless r["lines"].any?{|l|l.dig('result','complete')}
 index+=1
 owner,name=r['method'].split(/[.#]/)
 name="narrow_probe_#{index}" if ENV.fetch("TRIAL").to_i==index
 r["lines"].each do |v|
  ref=v["reference"]
  next unless ref&&ref["kind"]=="test double"
  want[[File.expand_path(ref["path"]),ref["line"],name]]=owner.delete_prefix('::')
 end
end
raise if want.empty?
seen={}
at_exit{puts "AUDIT #{[want.keys.all?{|k|seen.key?(k)},seen.values.flatten.uniq].inspect}"}
trace=TracePoint.new(:call){|t|
 next unless [:stubs,:expects].include?(t.method_id)&&t.defined_class.name=="Mocha::ObjectMethods"
 arg=t.binding.local_variable_get(t.parameters.first.last)
 next unless arg.is_a?(Symbol)
 loc=caller_locations.find{|l|l.absolute_path&.start_with?(Dir.pwd+"/test/")}
 next unless loc
 key=[loc.absolute_path,loc.lineno,arg.to_s]
 next unless want[key]
 obj=t.self
 if obj.class.name=="Mocha::ClassMethods::AnyInstance"
  klass=obj.send(:stubba_object)
  match=klass.name==want[key] && klass.instance_method(arg).owner==klass
 else
  match=Module===obj && obj.name==want[key] && obj.method(arg).owner==obj.singleton_class
 end
 (seen[key]||=[])<<match
}
trace.enable
want.keys.map(&:first).uniq.each{|f|require f}
