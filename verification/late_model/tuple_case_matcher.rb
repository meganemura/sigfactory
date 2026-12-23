require "test_helper"
class TupleCaseMatcher < Minitest::Test
 def test_result
  form = ENV.fetch("FORM","direct")
  src = <<~SRC
   class Matcher
     def ===(value)
       value.reverse!
       true
     end
   end
   class Sample
     def pair = [1,"a"]
     def first_value
       a = pair
       case a
       when Matcher.new then nil
       end
       a[0].odd?
     end
   end
  SRC
  case form
  when "klass"
    src = src.sub("def ===", "def self.===").sub("when Matcher.new", "when Matcher")
  when "constant"
    src = src.sub("class Sample", "Pattern = Matcher.new\nclass Sample").sub("when Matcher.new", "when Pattern")
  end
  scope=Module.new
  scope.module_eval(src)
  error=assert_raises(NoMethodError) { scope.const_get(:Sample).new.first_value }
  assert_equal :odd?,error.name
  val=error.receiver
  assert_equal "a",val
  p form: form, value: val
  Dir.mktmpdir do |root|
    File.write(File.join(root,"sample.gemspec"),"Gem::Specification.new { |s| s.name = 'sample' }")
    Probe.write(root,"lib/sample.rb",src)
    assert_equal 0, Shop.sigfactory(root,"init").first
    File.write(File.join(root,"config/sigfactory.rb"),"Sigfactory.infer_types = true\n")
    code,out,err=Shop.sigfactory(root,"rbs")
    assert_equal 0,code,out+err
    rows=File.read(File.join(root,"sig/sigfactory/sample.rbs"))
    puts rows
    status,msg,stderr=Shop.sigfactory(root,"check","--no-baseline","lib/sample.rb")
    assert_includes [0,1],status,stderr
    puts msg
    assert_includes msg,"odd?"
  end
 end
end
