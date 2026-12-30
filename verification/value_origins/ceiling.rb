# The ceiling of new contracts: what is left once methods with a value of many
# classes, contracts that were tried and withdrawn, and results nobody uses are out.
load File.join(__dir__, "kinds.rb")
OUT=%r{RouteParameters::\w+#\[\]\z|Parameters#(\[\]|dig|fetch|require|expect|permit)\z|Session#\[\]\z|FlashHash#\[\]|JSON#parse\z|#credentials\z|Configuration#x\z|Rails\.cache\z|#connection\z|#arel_table\z|QueryMethods#arel\z|PlatformAgent|_Relation#(select|group)\z|#attributes\z|#read_attribute\z|Kernel#(send|public_send)\z|Tryable#try\z|Env#env\z|Relation#pluck}
DROPV=%r{Instrumentation#(render|redirect_to)\z|#respond_to\z|Collector#}
l=$rows.select{|r|cls(r)=="library: read"}
a,b=l.partition{_1[:name]=~OUT}
v,b=b.partition{_1[:name]=~DROPV}
puts "many classes or withdrawn #{a.size}; value nobody uses #{v.size}; rest #{b.size} places #{b.map{_1[:name]}.uniq.size} methods"
s=b.group_by{_1[:name]}.map{|n,x|[n,x.size]}.sort_by{-_2}
[10,20,40,80].each{|k| puts "top #{k}: #{s.first(k).sum(&:last)}"}
puts b.map{_1[:app]}.tally
puts s.first(40).count{|n,_| b.select{_1[:name]==n}.map{_1[:app]}.uniq.size>1}
puts "in two apps or more: #{b.group_by{_1[:name]}.select{|_,x|x.map{_1[:app]}.uniq.size>1}.sum{|_,x|x.size}}"
