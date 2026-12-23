require "test_helper"
class FlagShop < Minitest::Test
 def test_flags
  forms = ["full: true","full: true) { 1 }","full: false","**{full: false}","**opts","full: true, **{full: false}","full: no","full: nil","full: true","full: true) { 1 }"]
  methods = forms.each_index.map { |i| "  def read#{i}(x, full: true)\n    #{'x.name' if i < 8}\n    x.title if full\n  end" }
  calls = forms.each_with_index.map { |arg,i| "  def call#{i} = (opts = {full: no}; LabelCard.new.read#{i}(#{i < 8 ? 'Customer.new' : '7'}, #{arg}#{arg.end_with?('}') && arg.include?(') {') ? '' : ')'})" }
  src = "class LabelCard\n"+methods.join("\n")+"\nend\n"
  sites = "class CardCaller\n  def no = false\n"+calls.join("\n")+"\nend\n"
  sites = sites.gsub("read1(Customer.new, full: true) { 1 }", "read1(\n      Customer.new, full: true\n    ) { 1 }") if ENV["MULTILINE"] == "1"
  Dir.mktmpdir do |root|
   Shop.copy(root,database:true)
   File.open(File.join(root,"config/sigfactory.rb"),"a") { _1.puts "\nSigfactory.infer_types = true" }
   Probe.write(root,"app/models/label_card.rb",src)
   path="app/models/card_caller.rb"
   Probe.write(root,path,sites)
   require "open3"
   script='require "./config/environment"; puts JSON.generate((0...10).select { |i| begin; CardCaller.new.public_send("call#{i}"); false; rescue NoMethodError => e; raise unless e.name == :title; true; end })'
   out,err,status=Bundler.with_unbundled_env { Open3.capture3(RbConfig.ruby,"-e",script,chdir:root) }
   assert status.success?,err
   actual=JSON.parse(out.lines.last)
   p actual: actual
   assert_equal [0,1,8,9],actual
   code,out,err=Shop.sigfactory(root,"rbs")
   assert_equal 0,code,out+err
   puts File.read(File.join(root,"sig/sigfactory/label_card.rbs"))
   status,msg,stderr=Shop.sigfactory(root,"check","--no-baseline",path)
   assert_includes [0,1],status,stderr
   puts msg
   warned=msg.scan(/card_caller.rb:(\d+):/).flatten.filter_map { |n| sites.lines[n.to_i-1][/def call(\d+)/,1]&.to_i }.uniq
   p actual: actual,warned: warned
   assert_empty warned-actual
   assert_includes warned,0
   assert_includes warned,1
  end
 end
end
