require "json"
def read(root,path)
 JSON.parse(File.read(root+'/'+path))
end
def sig(root)
 Dir.chdir(root){Dir['sig/**/*.rbs'].sort.to_h{|f|[f,File.binread(f)]}}
end
plan=JSON.parse(File.read('/tmp/plan'))
a,b=%w[/tmp/base/checked /tmp/checked].map{|root|sig(root)}
plan.each{|f,text,_|a[f]=text.b}
p planned_only:a==b,missing:!(a.keys-b.keys).empty?,extra:!(b.keys-a.keys).empty?
x,y=%w[/tmp/base/checked /tmp/checked].map{|root|read(root,'.sigfactory/results.json')}
p %w[methods parameters variables].to_h{|k|[k,x.fetch(k).tally==y.fetch(k).tally]}
v,w=%w[/tmp/base/compiled /tmp/compiled].map{|root|read(root,'calls.json')['files'].to_h{|f|[f['path'],f]}}
p same_files:v.keys.sort==w.keys.sort
%w[diagnostics calls results].each do |k|
 p [k,(v.keys|w.keys).filter_map{|path|
 u,z=[v,w].map{|h|h.dig(path,k)||[]}
 next if u==z
 next :length if u.size!=z.size
 u.zip(z).flat_map{|l,r|(l.keys|r.keys).reject{|s|l[s]==r[s]}}.uniq
 }.uniq]
end
