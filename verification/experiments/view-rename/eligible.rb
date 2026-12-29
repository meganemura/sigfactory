require "tydy"
require_relative "source_guard"
require_relative "view_guard"
calls=Tydy::Calls.read('/cache/auto-exact.json')
source=Tydy::Source.new(Dir.pwd,calls.ruby_paths)
builder=RBS::DefinitionBuilder.new(env:Tydy::Hierarchy.load(calls,Dir.pwd).env)
texts=Dir['**/*.{rb,rake,ru}','Rakefile','Gemfile'].reject{|p|p.start_with?('tmp/','vendor/')}.to_h{|p|[p,File.read(p)]}
pairs=Hash.new{|h,k|h[k]=[]}
calls.signature_diagnostics.each do |file,d|
 next unless d["code"]=="RBS::ModuleSelfTypeError"
 host=d["message"][/([:\w]+) <: ::ActionView::Base/,1]&.delete_prefix("::")
 next unless host && file.start_with?("sig/sigfactory/")
 next unless File.read(file).include?("class ::#{host} < ::ActionView::TestCase")
 name=File.readlines(file).fetch(d["start"]["line"]-1).strip[/\Ainclude ::([A-Z]\w*)\z/,1]
 pairs[name]<<host if name
end
plans=[]
pairs.each do |name,classes|
 classes.uniq!
 next unless SourceGuard.check(texts,name,classes)==:candidate
 paths=texts.keys.select{|p|p.start_with?('app/helpers/')&&texts[p].match?(/^module #{name}\s*$/)}
 next unless paths.one?&&calls.ruby_paths.include?(paths.first)
 path=paths.first
 owners=[*classes,'ActionView::Base','ActionView::Helpers'].map do |n|
  defn=builder.build_instance(RBS::TypeName.parse("::"+n))
  ->(key){m=defn.methods[key];m&&["#{m.defined_in}##{key}",m.method_types.map(&:to_s),m.accessibility]}
 end
 verdict=ViewGuard.check(texts[path],name,owners) do |node|
  cs=calls.named(node.name.to_s).select{|c|c.path==path&&source.offset(path,c.line,c.column)==node.location.start_offset}
  cs.first.decls.first if cs.one? && cs.first.kind=='typed' && cs.first.decls.length==1
 end
 next unless verdict==:candidate
 next if calls.each_call.any?{|c|c.decls.any?{|d|d.start_with?("::#{name}::_View#")}}
 pattern=/^module ::#{name} : ::ActionView::Base(?:, ::#{name}::_View)?$/
 files=Dir["sig/sigfactory/**/*.rbs"].select{|p|File.read(p).match?(pattern)}
 next unless files.one?
 orig=File.read(files.first)
 next unless orig.scan(pattern).size==1
 decl=orig.sub(pattern,"module ::#{name} : ::Object, ::ActionView::Helpers")
 RBS::Parser.parse_signature(decl)
 methods=Prism.parse(texts[path]).value.statements.body.first.body.body.map{|m|"::#{name}##{m.name}"}
 plans<<[files.first,decl,methods]
end
puts "candidate #{plans.any?}"
exit if plans.empty?
raise unless plans.map(&:first).uniq.length==plans.length
File.write("/tmp/methods",plans.flat_map(&:last).uniq.join("\n")+"\n")
File.write("/tmp/plan",JSON.generate(plans))
