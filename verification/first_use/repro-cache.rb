require "test_helper"
d=Dir.mktmpdir("demo-")
puts d
ShopFacts.lay_shop(d)
Dir.chdir(d) do
  FileUtils.mkdir_p(%w[.bundle lib sig/hand])
  File.write(".bundle/config","---\nBUNDLE_PATH: #{ENV.fetch('SHOP_BUNDLE')}\nBUNDLE_FROZEN: true\n")
  File.write("Steepfile",File.read("Steepfile").sub('"app", "test"', '"app", "lib"'))
  File.write("lib/basket.rb", "class Basket\n include Enumerable\n def each(&block) = [].each(&block)\n def size = 0\nend\n")
  File.write("app/models/cart_list.rb","require_relative '../../lib/basket'\nclass CartList\n def basket = Basket.new\nend\n")
  File.open("config/application.rb","a"){|f|f.puts "require_relative '../lib/basket'"}
  File.open("config/sigfactory.rb","a"){|f|f.puts "Sigfactory.infer_types = true"}
  o,st=Open3.capture2e(Bundler.unbundled_env,RbConfig.ruby,"bin/rails","db:schema:load",unsetenv_others:true)
  abort o[0,400] unless st.success?
end
3.times do |i|
 f=File.join(d,"sig/hand/basket.rbs")
 File.write(f,"class Basket\n def size: () -> Integer\nend\n") if i==1
 File.rename(f,File.join(d,"saved")) if i==2
 status,out,err=Shop.sigfactory(d,"rbs")
 abort err[0,400] unless status==0
 data=JSON.parse(File.read(File.join(d,".sigfactory/facts.json")))
 p [i,%w[namespaces outside patches].map{|k|data[k].count{|r| r["name"]=="Basket"||r.dig("namespace","name")=="Basket"}},Dir["#{d}/sig/sigfactory/**/*.rbs"].sum{|file|File.read(file).lines.count{|l|l.include?("def each:")&&l.include?("self: untyped")}}]
end
