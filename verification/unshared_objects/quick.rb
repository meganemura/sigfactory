# ruby quick.rb DIR..., from the checkout to test: what UnsharedObjects says of the family in each case file, without a shop
$:.unshift "#{Dir.pwd}/lib"; require "sigfactory"; require "sigfactory/workspace"; require "set"
U=Sigfactory::UnsharedObjects
ANS=(Class.instance_methods|Object.new.methods).map(&:to_s).to_set
def judge(files)
  rows=files.select{_1.end_with?(".rb")}.flat_map{|_,t| Sigfactory::Outline.of(t)}
  own=rows.group_by(&:name)
  up=own.transform_values{|r| r.flat_map{[*[_1.superclass,*_1.includes,*_1.extends].compact.map{|x| x.respond_to?(:path) ? x.path.delete_prefix("::") : x.to_s}]}.compact.uniq}
  clo=->(n,seen=Set[]){ (up[n]||[]).each{|x| x=x.delete_prefix("::"); clo.(x,seen) if own.key?(x)&&seen.add?(x)}; seen}
  mix=own.keys.to_h{[_1,clo.(_1)]}
  thrown=%w[Exception StandardError RuntimeError ArgumentError]
  sup=->(n){ up[n].to_a.find{|x| own[x]&.first&.kind=="class"}}
  fams=own.select{|n,r| r.any?{_1.kind=="class"}}.keys.group_by{|n| t=n; while (s=sup.(t)); t=s; end; t}.map{|top,ns|
    m=ns.flat_map{|n| own[n].flat_map(&:defined_methods)}; s,o=m.partition(&:singleton)
    U::Family.new(names:ns.sort,objects:o.to_set(&:name),classes:s.to_set(&:name),module:false,alone:(up[top]-["Object"]).none?{|x| %w[Struct Data Comparable Enumerable].include?(x)||thrown.include?(x)},thrown:up[top].any?{thrown.include?(_1)})}
  names=files.flat_map{|p,t| Sigfactory::Parameters.names_in(p,t)}
  spelled=names.filter_map{_1.name if %w[symbol string run made].include?(_1.how)}.to_set
  hidden=own.flat_map{|n,r| r.flat_map(&:defined_methods).reject{_1.visibility=="public"}.map{[n,_1.name]}}.to_set
  kept,lost=U.new(files,spelled,hidden,up.values.flatten.to_set,answered:ANS,mixed:mix).of(fams)
  [kept,lost]
end
ARGV.each{|dir| Dir["#{dir}/*.rb"].sort.each{|f| m=Module.new; m.module_eval(File.read(f)); shop=m.const_get(:SHOP); tgt=m.const_get(:CASES)[0][3]
  owner=tgt.split("#").first; k,l=judge(shop["write"]); fam=k.keys.find{_1.names.include?(owner)}
  puts "#{File.basename(f,"_shop_cases.rb").ljust(28)} #{fam ? "KEPT named=#{k[fam].named.to_a} calls=#{k[fam].calls.map{|c| "#{File.basename c[0]}:#{c[1]} #{c[2]}"}.join(", ")}" : l.find{|x,_| x.names.include?(owner)}&.last}"[0,330]}}
