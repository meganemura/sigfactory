require "test_helper"
require "open3"
require "rbs"
class KeywordOmission < Minitest::Test
 def test_boundary
  Dir.mktmpdir do |root|
   Shop.copy(root, database: true)
   File.open(File.join(root,"config/sigfactory.rb"),"a"){ _1.puts "\nSigfactory.infer_types = true" }
   path="app/models/keyword_sample.rb"
   Probe.write(root,path,<<~SRC)
    class KeywordSample
      def absent = via
      def empty = via(**{})
      def null = via(**{item: nil})
      def negative = via(item: false)
      def first = direct(item: 3)
      def second = direct(item: 2)
      def third = direct(item: 4)
      def control = fixed(item: 1)
      private
      def via(**options) = target(**options)
      def target(item: "default") = item
      def direct(item: "default") = item
      def fixed(item: 2) = item
    end
   SRC
   script = 'require "./config/environment"; r=KeywordSample.new; raise unless r.send(:direct) == "default"; p %i[absent empty null negative first second third control].map { r.public_send(_1) }'
   out,err,ok=Bundler.with_unbundled_env {Open3.capture3(RbConfig.ruby,"-e",script,chdir:root)}
   assert ok.success?,err
   assert_equal ["default","default",nil,false,3,2,4,1].inspect,out.lines.last.strip
   code,msg,err=Shop.sigfactory(root,"check","--no-baseline",path)
   puts msg;assert_includes [0,1],code,err
   sig=File.read(File.join(root,"sig/sigfactory/keyword_sample.rbs"))
   puts sig
   assert_equal 1,RBS::Parser.parse_signature(sig).last.size
   method = RBS::Parser.parse_signature(sig).last.first.members.find { _1.respond_to?(:name) && _1.name == :direct }
   method.overloads.each do |overload|
     type = overload.method_type.type
     next unless type.optional_keywords.key?(:item)
     refute_equal "::Integer", type.return_type.to_s, "Omitting item returns String outside the observed caller set"
   end
  end
 end
end
