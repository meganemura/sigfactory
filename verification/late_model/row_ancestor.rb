require 'test_helper'
class RowScope < Minitest::Test
 def test_lookup
  inverse = ENV["INVERSE"] == "1"
  handler = "def method_missing(name, *) = 5"
  rows = <<~RUBY
   module Answering
     #{handler unless inverse}
   end
   module Outer
     class Parent
       module Answering
         #{handler if inverse}
       end
     end
     class Closed < Parent
       include Answering
     end
     class Dynamic
       include ::Answering
     end
   end
   class Ordinary
   end
  RUBY
  calls = %w[Outer::Closed.new.total Outer::Dynamic.new.total Ordinary.new.total]
  Dir.mktmpdir { |dir| path = File.join(dir, "rows.rb"); File.write(path, rows); load path }
  actual = calls.each_index.select { |i| begin; eval(calls[i]); false; rescue NoMethodError; true; end }
  assert_equal (inverse ? [1,2] : [0,2]), actual
  Dir.mktmpdir do |dir|
   Shop.copy(dir,database:true)
   File.write(File.join(dir,"config/sigfactory.rb"),"Sigfactory.check_tests = true\n",mode:"a")
   Probe.write(dir,"test/rows.rb",rows)
   Probe.write(dir,"test/holder.rb","require_relative 'rows'\nclass Holder\n"+calls.each_with_index.map { |call,i| " def self.call#{i} = #{call}\n" }.join+"end\n")
   code,out,err = Shop.sigfactory(dir,"check","--no-baseline","test/holder.rb")
   puts out,err
   assert_includes [0,1],code
   assert_equal actual,out.scan(%r{^test/holder.rb:(\d+):}).flatten.map { _1.to_i - 3 }.uniq.sort
  end
 end
end
