require 'json'
records=%w[original shared override].map do |mode|
 files=JSON.parse(File.read("/tmp/#{mode}.json")).fetch("files")
 raise if files.empty?
 diags=files.flat_map{|f|f.fetch("diagnostics",[]).map{|d|d['code']}}
 calls=files.flat_map{|f|f.fetch("calls",[]).select{|c|%w[render_label badge].include?(c["method_name"])}.map{|c|c.values_at('method_name','kind','return_type','method_decls')}}
 p [mode,diags.uniq,calls.uniq]
 [diags,calls]
end
raise unless records[0][0].uniq==["RBS::ModuleSelfTypeError"]
raise unless records[1][0].empty? && records[1][1]==records[0][1] && records[1][1].size==3
raise unless records[2]==records[1]
require "tydy"
require_relative "view_guard"
calls=Tydy::Calls.read("/tmp/override.json")
def verdict(calls)
  builder=RBS::DefinitionBuilder.new(env:Tydy::Hierarchy.load(calls,Dir.pwd).env)
  hosts=["ActionView::Base","ExampleTest","ActionView::Helpers"].map do |name|
    d=builder.build_instance(RBS::TypeName.parse("::"+name))
    ->(n){m=d.methods[n];m&&["#{m.defined_in}##{n}",m.method_types.map(&:to_s),m.accessibility]}
  end
  src=File.read("model.rb")[/^module Example\n.*?^end$/m]
  ViewGuard.check(src,"Example",hosts){|n|calls.named(n.name.to_s).first.decls.first}
end
raise unless verdict(calls)==:dispatch
file='sig/original.rbs'
File.write(file,File.read(file).sub("    def render_label: () -> Integer\n",""))
raise unless verdict(Tydy::Calls.read("/tmp/shared.json"))==:candidate
puts 'runtime and signature assertions passed'
