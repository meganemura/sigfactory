require "test_helper"
class Emit < Minitest::Test
 def test_emit
  Dir.mktmpdir do |root|
   Shop.copy(root, database: true)
   File.open(File.join(root,"config/sigfactory.rb"),"a") { _1.puts "\nSigfactory.infer_types = true" }
   {"forwarded_reads"=>"forwarded_needs", "around"=>"yielded_needs"}.each do |file,name|
    body=File.read(File.join(__dir__,name+".rb")).split("<<~'SRC'\n")[1].split("\nSRC")[0]
    eval(body)
    Probe.write(root,"app/models/#{file}.rb",body)
   end
   %i[escape returns nested].each { assert_equal :ok,Around.new.public_send(_1,7) }
   %i[omitted overwritten rebound].each { assert_equal :ok,ForwardedReads.new.public_send(_1,7) }
   code,msg,err=Shop.sigfactory(root,"rbs")
   assert_equal 0,code,msg+err
   rows = %w[around forwarded_reads].flat_map { File.readlines(File.join(root,"sig/sigfactory/#{_1}.rbs")) }
   targets = rows.grep(/def (escape|returns|nested|omitted|overwritten|rebound):/)
   assert_equal 6, targets.size
   assert_empty targets.reject { _1.include?("(untyped x)") }
  end
 end
end
